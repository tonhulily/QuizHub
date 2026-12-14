import 'dart:convert';
import 'dart:typed_data';

/// Một câu hỏi đọc được từ file .txt.
class ParsedQuestion {
  final String content;

  /// Nội dung các phương án theo thứ tự A, B, C...
  final List<String> options;

  /// Chỉ số (từ 0) của đáp án đúng trong [options].
  final int correctIndex;

  /// Dòng bắt đầu câu hỏi trong file (từ 1).
  final int line;

  const ParsedQuestion({
    required this.content,
    required this.options,
    required this.correctIndex,
    required this.line,
  });
}

/// Một câu sai định dạng.
class ParseIssue {
  /// Dòng phát hiện lỗi (từ 1).
  final int line;
  final String message;

  const ParseIssue(this.line, this.message);

  @override
  String toString() => 'Dòng $line: $message';
}

/// Lỗi khiến cả file không dùng được (không phải .txt, rỗng, sai mã hoá,
/// có câu sai định dạng...). [message] là câu báo tiếng Việt cho người dùng.
class QuestionImportException implements Exception {
  final String message;

  /// Các câu sai định dạng (nếu có) để người dùng biết sửa ở đâu.
  final List<ParseIssue> issues;

  const QuestionImportException(this.message, {this.issues = const []});

  @override
  String toString() => message;
}

/// Kết quả đọc file.
class QuestionImportResult {
  final List<ParsedQuestion> questions;

  const QuestionImportResult(this.questions);
}

/// Đọc file câu hỏi dạng .txt (xem `assets/import/cau_hoi_mau.txt`):
///
/// ```text
/// Nội dung câu hỏi (viết trên 1 dòng)
/// A. Nội dung đáp án
/// B. Nội dung đáp án
/// ... (có thể tới Z.)
/// ANSWER: B
/// ```
///
/// - Đáp án đánh chữ liên tiếp từ A, ít nhất 2 đáp án; `ANSWER` là đúng 1 chữ
///   cái đã có ở trên.
/// - Câu kết thúc ở dòng `ANSWER`; dòng trống giữa các câu được bỏ qua.
/// - UTF-8 (kể cả có BOM), xuống dòng Windows hoặc Unix.
///
/// Có bất kỳ câu nào sai định dạng thì từ chối cả file: ném
/// [QuestionImportException] kèm danh sách lỗi.
class QuestionTxtParser {
  QuestionTxtParser._();

  static const int minOptions = 2;
  static const int maxOptions = 26; // A - Z

  /// Giới hạn kích thước file, tránh đọc nhầm file rất lớn.
  static const int maxFileBytes = 1024 * 1024;

  static final _option = RegExp(r'^([A-Z])\.(?:\s+(.*))?$');
  static final _badOption = RegExp(
    r'^\(?([A-Za-z])(?:\)|\s*[:/]|\s+[.)]|(?<=^[a-z])\.|(?<=^[A-Z])\.(?=\S))',
  );
  static final _answer = RegExp(r'^ANSWER\s*:\s*(.*)$', caseSensitive: false);

  /// Kiểm tra tên file rồi đọc [bytes].
  static QuestionImportResult parseFile(String fileName, Uint8List bytes) {
    if (!fileName.toLowerCase().endsWith('.txt')) {
      throw const QuestionImportException(
        'File không đúng định dạng. Hãy chọn file .txt.',
      );
    }
    if (bytes.length > maxFileBytes) {
      throw const QuestionImportException('File quá lớn (tối đa 1 MB).');
    }
    return parseString(decode(bytes));
  }

  /// Giải mã UTF-8, bỏ BOM nếu có.
  static String decode(Uint8List bytes) {
    var data = bytes;
    if (data.length >= 3 &&
        data[0] == 0xEF &&
        data[1] == 0xBB &&
        data[2] == 0xBF) {
      data = Uint8List.sublistView(data, 3);
    }
    try {
      return utf8.decode(data);
    } on FormatException {
      throw const QuestionImportException(
        'File không đúng mã hoá UTF-8. Hãy lưu lại file với mã hoá UTF-8 '
        'rồi thử lại.',
      );
    }
  }

  static QuestionImportResult parseString(String text) {
    // BOM còn sót khi chuỗi được đưa vào trực tiếp
    if (text.startsWith('﻿')) text = text.substring(1);
    if (text.trim().isEmpty) {
      throw const QuestionImportException('File rỗng, không có câu hỏi nào.');
    }
    final lines = text.split(RegExp(r'\r\n|\r|\n'));
    final questions = <ParsedQuestion>[];
    final issues = <ParseIssue>[];

    String? content;
    var contentLine = 0;
    final options = <String>[];

    // Sau một lỗi giữa câu: bỏ qua tới hết dòng ANSWER của câu đó.
    var skipping = false;

    void reset() {
      content = null;
      options.clear();
    }

    void fail(int line, String message) {
      issues.add(ParseIssue(line, message));
      reset();
    }

    for (var i = 0; i < lines.length; i++) {
      final lineNo = i + 1;
      final line = lines[i].trim();
      if (line.isEmpty) continue;

      final answer = _answer.firstMatch(line);
      final option = answer == null && content != null
          ? _option.firstMatch(line)
          : null;

      if (skipping) {
        if (answer != null) skipping = false;
        continue;
      }

      if (answer != null) {
        final c = content;
        if (c == null) {
          fail(lineNo, 'dòng ANSWER không thuộc câu hỏi nào.');
          continue;
        }
        if (options.length < minOptions) {
          fail(
            contentLine,
            'câu "${_short(c)}" cần ít nhất $minOptions đáp án.',
          );
          continue;
        }
        final value = answer.group(1)!.trim().toUpperCase();
        if (!RegExp(r'^[A-Z]$').hasMatch(value)) {
          fail(lineNo, 'ANSWER phải là đúng 1 chữ cái (VD: ANSWER: B).');
          continue;
        }
        final idx = value.codeUnitAt(0) - 65;
        if (idx >= options.length) {
          fail(
            lineNo,
            'ANSWER: $value không có trong các đáp án '
            '(A - ${_letter(options.length - 1)}).',
          );
          continue;
        }
        questions.add(
          ParsedQuestion(
            content: c,
            options: List.of(options),
            correctIndex: idx,
            line: contentLine,
          ),
        );
        reset();
        continue;
      }

      if (option != null) {
        final letter = option.group(1)!;
        final expected = _letter(options.length);
        if (options.length >= maxOptions) {
          fail(lineNo, 'mỗi câu tối đa $maxOptions đáp án (A - Z).');
          skipping = true;
          continue;
        }
        if (letter != expected) {
          fail(
            lineNo,
            'đáp án phải đánh chữ liên tiếp từ A: cần "$expected." '
            'nhưng gặp "$letter.".',
          );
          skipping = true;
          continue;
        }
        final text = (option.group(2) ?? '').trim();
        if (text.isEmpty) {
          fail(lineNo, 'đáp án $letter đang để trống.');
          skipping = true;
          continue;
        }
        options.add(text);
        continue;
      }

      final c = content;
      // Đáp án viết sai kiểu ("A)", "a.", "A.một"...)
      final expected = _letter(options.length);
      if (c != null &&
          _badOption.firstMatch(line)?.group(1)?.toUpperCase() == expected) {
        fail(
          lineNo,
          'đáp án phải viết dạng "$expected. nội dung": chữ in hoa, dấu chấm, '
          'rồi dấu cách.',
        );
        skipping = true;
        continue;
      }

      // Dòng thường: nội dung câu hỏi mới
      if (c != null) {
        if (options.isEmpty) {
          // Nội dung câu hỏi viết trên nhiều dòng
          fail(
            contentLine,
            'nội dung câu hỏi phải viết trên 1 dòng, ngay sau là các đáp án.',
          );
          skipping = true;
          continue;
        }
        // Câu trước thiếu ANSWER: báo lỗi rồi coi dòng này là câu mới
        fail(contentLine, 'câu "${_short(c)}" thiếu dòng ANSWER.');
      }
      content = line;
      contentLine = lineNo;
    }

    if (content case final c?) {
      fail(contentLine, 'câu "${_short(c)}" thiếu dòng ANSWER.');
    }

    if (issues.isNotEmpty || questions.isEmpty) {
      throw QuestionImportException(
        questions.isEmpty
            ? 'Không có câu hỏi hợp lệ nào trong file. Hãy kiểm tra lại định '
                  'dạng.'
            : 'File có ${issues.length} câu sai định dạng. Hãy sửa hết rồi tải '
                  'lại.',
        issues: issues,
      );
    }
    return QuestionImportResult(questions);
  }

  static String _letter(int i) => String.fromCharCode(65 + i);

  static String _short(String s) =>
      s.length <= 40 ? s : '${s.substring(0, 40)}…';
}
