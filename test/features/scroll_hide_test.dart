import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/features/shell/scroll_hide.dart';

const _barKey = Key('bar');
const _barHeight = 100.0;

Widget _harness(ScrollHideController c, Widget body) => MaterialApp(
  home: Scaffold(
    body: Column(
      children: [
        CollapsibleBars(
          controller: c,
          child: const SizedBox(key: _barKey, height: _barHeight),
        ),
        Expanded(
          child: ScrollHideArea(controller: c, child: body),
        ),
      ],
    ),
  ),
);

Widget _longList() => ListView.builder(
  key: const Key('list'),
  itemCount: 100,
  itemBuilder: (_, i) => SizedBox(height: 60, child: Text('Dòng $i')),
);

double _barHeightNow(WidgetTester t) =>
    t.getSize(find.byType(CollapsibleBars)).height;

void main() {
  testWidgets('Đã ẩn thì cuộn ngược ngắn chưa hiện, đủ 1 giây mới hiện', (
    t,
  ) async {
    final c = ScrollHideController();
    await t.pumpWidget(_harness(c, _longList()));
    final list = find.byKey(const Key('list'));
    expect(_barHeightNow(t), _barHeight);

    await t.drag(list, const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(_barHeightNow(t), 0);

    await t.timedDrag(
      list,
      const Offset(0, 100),
      const Duration(milliseconds: 400),
    );
    await t.pumpAndSettle();
    expect(_barHeightNow(t), 0);

    await t.timedDrag(list, const Offset(0, 300), const Duration(seconds: 2));
    await t.pumpAndSettle();
    expect(c.visible, isTrue);
    expect(_barHeightNow(t), _barHeight);
  });

  testWidgets('Về đầu danh sách thì luôn hiện', (t) async {
    final c = ScrollHideController();
    await t.pumpWidget(_harness(c, _longList()));

    await t.drag(find.byKey(const Key('list')), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(c.visible, isFalse);

    await t.fling(find.byKey(const Key('list')), const Offset(0, 800), 4000);
    await t.pumpAndSettle();
    expect(c.visible, isTrue);
  });

  testWidgets('Cuộn rất nhẹ (rung tay) không làm ẩn thanh', (t) async {
    final c = ScrollHideController();
    await t.pumpWidget(_harness(c, _longList()));

    await t.drag(find.byKey(const Key('list')), const Offset(0, -15));
    await t.pumpAndSettle();
    expect(c.visible, isTrue);
  });

  testWidgets('Danh sách chỉ dài hơn màn một chút thì không ẩn (tránh nháy)', (
    t,
  ) async {
    final c = ScrollHideController();
    await t.pumpWidget(
      _harness(
        c,
        ListView(children: const [SizedBox(height: 640, child: Text('x'))]),
      ),
    );
    await t.drag(find.byType(ListView), const Offset(0, -80));
    await t.pumpAndSettle();
    expect(c.visible, isTrue);
    expect(_barHeightNow(t), _barHeight);
  });

  testWidgets('Danh sách ngắn không cuộn được thì không ẩn', (t) async {
    final c = ScrollHideController();
    await t.pumpWidget(
      _harness(
        c,
        ListView(
          key: const Key('list'),
          children: const [Text('Chỉ có một dòng')],
        ),
      ),
    );

    await t.drag(find.byKey(const Key('list')), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(c.visible, isTrue);
  });

  testWidgets('Cuộn ngang (chip lọc, ảnh) không làm ẩn thanh', (t) async {
    final c = ScrollHideController();
    await t.pumpWidget(
      _harness(
        c,
        ListView.builder(
          key: const Key('list'),
          scrollDirection: Axis.horizontal,
          itemCount: 50,
          itemBuilder: (_, i) => SizedBox(width: 120, child: Text('Chip $i')),
        ),
      ),
    );

    await t.drag(find.byKey(const Key('list')), const Offset(-400, 0));
    await t.pumpAndSettle();
    expect(c.visible, isTrue);
  });

  testWidgets('Thanh đi theo ngón tay, danh sách chưa cuộn khi đang thu', (
    t,
  ) async {
    final c = ScrollHideController();
    await t.pumpWidget(_harness(c, _longList()));
    final list = find.byKey(const Key('list'));
    double top() => t.getTopLeft(find.text('Dòng 1')).dy;

    final finger = await t.startGesture(t.getCenter(list));
    await finger.moveBy(const Offset(0, -30));
    await t.pump();
    final startBar = _barHeightNow(t);
    final startTop = top();

    await finger.moveBy(const Offset(0, -40));
    await t.pump();
    // Thanh thu đúng 40 và nội dung cũng chỉ đi 40 (không gấp đôi)
    expect(startBar - _barHeightNow(t), moreOrLessEquals(40));
    expect(startTop - top(), moreOrLessEquals(40));
    await finger.up();
    await t.pumpAndSettle();
  });

  testWidgets('Thả tay lưng chừng thì trượt nốt, không đứng nửa vời', (
    t,
  ) async {
    final c = ScrollHideController();
    await t.pumpWidget(_harness(c, _longList()));

    // Đang ở giữa trang và thanh đang hiện
    await t.drag(find.byKey(const Key('list')), const Offset(0, -400));
    await t.pumpAndSettle();
    c.show();
    await t.pumpAndSettle();

    await t.timedDrag(
      find.byKey(const Key('list')),
      const Offset(0, -80),
      const Duration(seconds: 1),
    );
    await t.pumpAndSettle();
    expect(_barHeightNow(t), 0);
  });

  testWidgets('Lúc thanh trượt ra, nội dung không bị đẩy đi', (t) async {
    final c = ScrollHideController();
    await t.pumpWidget(_harness(c, _longList()));
    final list = find.byKey(const Key('list'));
    await t.drag(list, const Offset(0, -2000));
    await t.pumpAndSettle();
    expect(_barHeightNow(t), 0);

    // Một mục đang nằm giữa màn
    final item = find.text('Dòng 36');
    final before = t.getTopLeft(item).dy;
    c.show();
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 16));
      expect(t.getTopLeft(item).dy, moreOrLessEquals(before, epsilon: 0.5));
    }
    expect(_barHeightNow(t), _barHeight);
  });

  testWidgets('Vuốt liên tục qua lúc thanh hiện lại: nội dung không nhảy', (
    t,
  ) async {
    final c = ScrollHideController();
    await t.pumpWidget(_harness(c, _longList()));
    final list = find.byKey(const Key('list'));
    await t.drag(list, const Offset(0, -3000));
    await t.pumpAndSettle();

    // Dòng đang nằm giữa màn
    Finder middle() {
      for (var i = 0; i < 100; i++) {
        final f = find.text('Dòng $i');
        if (f.evaluate().isNotEmpty && t.getTopLeft(f).dy > 250) return f;
      }
      throw StateError('không thấy dòng nào');
    }

    final finger = await t.startGesture(t.getCenter(list));
    await finger.moveBy(const Offset(0, 30));
    await t.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 100; i++) {
      final item = middle();
      final before = t.getTopLeft(item).dy;
      await finger.moveBy(const Offset(0, 6));
      await t.pump(const Duration(milliseconds: 16));
      expect(t.getTopLeft(item).dy - before, moreOrLessEquals(6, epsilon: 0.5));
    }
    expect(_barHeightNow(t), _barHeight);
    await finger.up();
    await t.pumpAndSettle();
    expect(_barHeightNow(t), _barHeight);
  });

  testWidgets('show() (đổi tab) hiện lại thanh đang ẩn', (t) async {
    final c = ScrollHideController();
    await t.pumpWidget(_harness(c, _longList()));

    await t.drag(find.byKey(const Key('list')), const Offset(0, -300));
    await t.pumpAndSettle();
    expect(c.visible, isFalse);

    c.show();
    await t.pumpAndSettle();
    expect(_barHeightNow(t), _barHeight);
  });
}
