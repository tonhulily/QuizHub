import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/features/question_bank/widgets/sticky_question_list.dart';

const _long =
    'Câu hỏi rất dài dòng thứ nhất, nói về cây AVL và cách cân bằng lại sau '
    'khi chèn một nút mới vào cây, kèm theo nhiều chi tiết phụ để kiểm tra '
    'việc cắt bớt nội dung khi phần đầu câu dính ở trên cùng màn hình. Thêm '
    'một đoạn nữa cho chắc chắn vượt quá ba dòng ở mọi cỡ chữ thông thường.';

Widget _app(Widget child) => MaterialApp(
  theme: AppTheme.lightTheme,
  home: Scaffold(body: child),
);

StickyQuestion _q(int n, {String? content, VoidCallback? onTap}) =>
    StickyQuestion(
      key: ValueKey(n),
      label: 'Câu $n',
      content: content ?? 'Nội dung câu $n',
      body: [
        for (var i = 0; i < 12; i++)
          SizedBox(height: 60, child: Text('Đáp án $n.$i')),
        ElevatedButton(onPressed: onTap, child: Text('Duyệt $n')),
      ],
    );

double _top(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  setUp(() {});

  testWidgets(
    'cuộn qua đáp án: "Câu N" đứng yên ở đầu, câu sau đẩy câu trước',
    (tester) async {
      tester.view
        ..physicalSize = const Size(400, 800)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(StickyQuestionList(questions: [_q(1), _q(2), _q(3)])),
      );

      final start = _top(tester, 'Câu 1');
      // Cuộn vào giữa đáp án của câu 1: đầu câu 1 vẫn ở trên cùng
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
      await tester.pump();
      expect(_top(tester, 'Câu 1'), closeTo(start, 1));
      expect(find.text('Đáp án 1.0').hitTestable(), findsNothing);

      // Cuộn tới câu 2: đầu câu 2 thế chỗ ở trên cùng, câu 1 bị đẩy đi
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -700));
      await tester.pump();
      expect(_top(tester, 'Câu 2'), closeTo(start, 1));
      expect(find.text('Câu 1').hitTestable(), findsNothing);

      // Cuộn ngược lại: câu 1 quay về đầu
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 700));
      await tester.pump();
      expect(_top(tester, 'Câu 1'), closeTo(start, 1));
    },
  );

  testWidgets('câu dài: tối đa 3 dòng, chạm để xem đầy đủ, không quá 1/3 màn', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app(StickyQuestionList(questions: [_q(1, content: _long)])),
    );

    final header = tester.getSize(find.byType(StickyQuestionHeader));
    expect(header.height, lessThanOrEqualTo(640 / 3));
    final text = tester.widget<Text>(find.text(_long));
    expect(text.maxLines, 3);
    expect(find.text('Chạm để xem đầy đủ'), findsOneWidget);

    await tester.tap(find.text('Chạm để xem đầy đủ'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsOneWidget);
  });

  testWidgets(
    'câu ngắn không có "Chạm để xem đầy đủ"; nút trong thân vẫn bấm được',
    (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _app(StickyQuestionList(questions: [_q(1, onTap: () => taps++)])),
      );
      expect(find.text('Chạm để xem đầy đủ'), findsNothing);

      // Cuộn tới cuối câu: đầu câu vẫn dính, nút ở dưới vẫn bấm được
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
      await tester.pumpAndSettle();
      expect(find.text('Câu 1').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Duyệt 1'));
      expect(taps, 1);
    },
  );

  testWidgets('đầu câu có nền đặc', (tester) async {
    await tester.pumpWidget(_app(StickyQuestionList(questions: [_q(1)])));
    final box = tester.widget<DecoratedBox>(
      find
          .descendant(
            of: find.byType(StickyQuestionHeader),
            matching: find.byType(DecoratedBox),
          )
          .first,
    );
    final color = (box.decoration as BoxDecoration).color!;
    expect(color.a, 1.0);
  });
}
