import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/features/question_bank/import/question_txt_parser.dart';

Uint8List _bytes(String s, {bool bom = false}) => Uint8List.fromList([
  if (bom) ...[0xEF, 0xBB, 0xBF],
  ...utf8.encode(s),
]);

QuestionImportResult _parse(String s) => QuestionTxtParser.parseString(s);

Matcher _throwsImport(String part) => throwsA(
  isA<QuestionImportException>().having(
    (e) => e.message,
    'message',
    contains(part),
  ),
);

void main() {
  const two =
      'Câu 1?\nA. Một\nB. Hai\nANSWER: B\n\nCâu 2?\nA. X\nB. Y\nC. Z\nANSWER: A\n';

  test('đọc từng câu: nội dung, đáp án, đáp án đúng', () {
    final r = _parse(two);
    expect(r.questions, hasLength(2));
    expect(r.questions[0].content, 'Câu 1?');
    expect(r.questions[0].options, ['Một', 'Hai']);
    expect(r.questions[0].correctIndex, 1);
    expect(r.questions[1].options, ['X', 'Y', 'Z']);
    expect(r.questions[1].correctIndex, 0);
    expect(r.questions[1].line, 6);
  });

  test('UTF-8 có BOM, xuống dòng Windows', () {
    final r = QuestionTxtParser.parseFile(
      'de.TXT',
      _bytes(two.replaceAll('\n', '\r\n'), bom: true),
    );
    expect(r.questions, hasLength(2));
    expect(r.questions[0].content, 'Câu 1?');
  });

  test('câu không có dòng trống ngăn cách vẫn đọc được', () {
    final r = _parse('Q1\nA. a\nB. b\nANSWER: A\nQ2\nA. a\nB. b\nANSWER: B');
    expect(r.questions, hasLength(2));
  });

  test('cho phép tới 26 đáp án A - Z', () {
    final opts = [
      for (var i = 0; i < 26; i++) '${String.fromCharCode(65 + i)}. Đáp án $i',
    ];
    final r = _parse('Nhiều đáp án?\n${opts.join('\n')}\nANSWER: Z');
    expect(r.questions.single.options, hasLength(26));
    expect(r.questions.single.correctIndex, 25);
  });

  test('file không phải .txt, rỗng, sai mã hoá', () {
    expect(
      () => QuestionTxtParser.parseFile('de.docx', _bytes(two)),
      _throwsImport('.txt'),
    );
    expect(
      () => QuestionTxtParser.parseFile('de.txt', _bytes('  \n\r\n')),
      _throwsImport('rỗng'),
    );
    expect(
      () => QuestionTxtParser.parseFile(
        'de.txt',
        Uint8List.fromList([0x43, 0xE2, 0x75, 0x0A]), // Latin-1 "Câu"
      ),
      _throwsImport('UTF-8'),
    );
  });

  test('không có câu hợp lệ nào thì báo lỗi kèm danh sách lỗi', () {
    expect(
      () => _parse('Câu 1?\nA. Một\nANSWER: A'),
      throwsA(
        isA<QuestionImportException>()
            .having((e) => e.message, 'message', contains('hợp lệ'))
            .having(
              (e) => e.issues.single.message,
              'issue',
              contains('ít nhất 2'),
            ),
      ),
    );
  });

  group('một câu sai thì từ chối cả file', () {
    List<ParseIssue> issuesOf(String text) {
      try {
        _parse(text);
      } on QuestionImportException catch (e) {
        return e.issues;
      }
      fail('phải từ chối file');
    }

    void expectSkip(String bad, String issuePart) {
      final issues = issuesOf('$bad\n\nĐúng?\nA. a\nB. b\nANSWER: A\n');
      expect(issues.single.message, contains(issuePart));
    }

    test('đáp án viết sai kiểu', () {
      for (final option in ['A) a', '(A) a', 'a. a', 'A.a', 'A: a']) {
        expectSkip('Sai?\n$option\nB. b\nANSWER: A', 'dạng "A. nội dung"');
      }
      expectSkip('Sai?\nA. a\nB) b\nANSWER: A', 'dạng "B. nội dung"');
    });

    test('ANSWER không có trong đáp án', () {
      expectSkip('Sai?\nA. a\nB. b\nANSWER: C', 'không có trong các đáp án');
    });
    test('ANSWER nhiều chữ cái', () {
      expectSkip('Sai?\nA. a\nB. b\nANSWER: AB', 'đúng 1 chữ cái');
    });
    test('đáp án không liên tiếp', () {
      expectSkip('Sai?\nA. a\nC. c\nANSWER: A', 'liên tiếp');
    });
    test('đáp án rỗng', () {
      expectSkip('Sai?\nA. a\nB.  \nANSWER: A', 'để trống');
    });
    test('thiếu ANSWER, câu sau vẫn đọc được', () {
      expectSkip('Sai?\nA. a\nB. b', 'thiếu dòng ANSWER');
    });
    test('nội dung viết trên nhiều dòng', () {
      expectSkip('Dòng 1\nDòng 2\nA. a\nB. b\nANSWER: A', '1 dòng');
    });
    test('ANSWER đứng một mình', () {
      expectSkip('ANSWER: A', 'không thuộc câu hỏi nào');
    });
  });

  test('câu mở đầu trông như đáp án vẫn là nội dung', () {
    final r = _parse(
      'C. Mác sinh năm nào?\nA. 1818\nB. 1820\nANSWER: A\n'
      '\nA. Einstein sinh ở đâu?\nA. Đức\nB. Mỹ\nANSWER: A',
    );
    expect(
      [for (final q in r.questions) q.content],
      ['C. Mác sinh năm nào?', 'A. Einstein sinh ở đâu?'],
    );
  });

  test('câu cuối thiếu ANSWER', () {
    expect(
      () => _parse('Đúng?\nA. a\nB. b\nANSWER: A\nCuối?\nA. a\nB. b'),
      throwsA(
        isA<QuestionImportException>()
            .having((e) => e.message, 'message', contains('1 câu sai'))
            .having((e) => e.issues.single.line, 'line', 5),
      ),
    );
  });

  test('file mẫu trong assets đọc được hết', () {
    final bytes = File('assets/import/cau_hoi_mau.txt').readAsBytesSync();
    final r = QuestionTxtParser.parseFile('cau_hoi_mau.txt', bytes);
    expect(r.questions, hasLength(3));
  });
}
