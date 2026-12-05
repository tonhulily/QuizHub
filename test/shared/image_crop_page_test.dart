import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quizhub/core/design_system/app_theme.dart';
import 'package:quizhub/shared/media/image_crop_page.dart';

Future<Uint8List> _makePng(
  int w,
  int h,
  List<(Rect, Color)> blocks, {
  Color background = Colors.white,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    Paint()..color = background,
  );
  for (final (rect, color) in blocks) {
    canvas.drawRect(rect, Paint()..color = color);
  }
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

class _Decoded {
  final int width;
  final int height;
  final ByteData rgba;
  _Decoded(this.width, this.height, this.rgba);

  Color at(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      rgba.getUint8(i + 3),
      rgba.getUint8(i),
      rgba.getUint8(i + 1),
      rgba.getUint8(i + 2),
    );
  }
}

Future<_Decoded> _decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return _Decoded(image.width, image.height, data!);
}

bool _isRed(Color c) => c.r > 0.8 && c.g < 0.2 && c.b < 0.2;
bool _isBlue(Color c) => c.b > 0.8 && c.r < 0.2 && c.g < 0.2;
bool _isGreen(Color c) => c.g > 0.5 && c.r < 0.2 && c.b < 0.2;
bool _isYellow(Color c) => c.r > 0.8 && c.g > 0.8 && c.b < 0.2;
bool _isOpaque(Color c) => c.a > 0.99;

Uint8List? _result;
bool _closed = false;

Future<void> _open(
  WidgetTester tester,
  Uint8List bytes, {
  required ImageCropShape shape,
  double aspect = 1,
  int outputWidth = 512,
}) async {
  _result = null;
  _closed = false;
  tester.view
    ..physicalSize = const Size(400, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              _result = await ImageCropPage.open(
                context,
                bytes: bytes,
                shape: shape,
                aspectRatio: aspect,
                outputWidth: outputWidth,
              );
              _closed = true;
            },
            child: const Text('mở'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('mở'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 300)),
  );
  await tester.pump();
}

Future<_Decoded> _save(WidgetTester tester) async {
  await tester.tap(find.text('Lưu'));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 500)),
  );
  await tester.pumpAndSettle();
  expect(_closed, isTrue, reason: 'màn căn ảnh phải đóng sau khi Lưu');
  expect(_result, isNotNull);
  final decoded = await tester.runAsync(() => _decode(_result!));
  return decoded!;
}

void main() {
  late Uint8List redBlue;
  late Uint8List greenYellow;
  late Uint8List dot;
  late Uint8List big;

  setUpAll(() async {
    big = await _makePng(1600, 1600, [
      (const Rect.fromLTWH(0, 0, 800, 1600), const Color(0xFFFF0000)),
    ]);
    redBlue = await _makePng(400, 200, [
      (const Rect.fromLTWH(0, 0, 200, 200), const Color(0xFFFF0000)),
      (const Rect.fromLTWH(200, 0, 200, 200), const Color(0xFF0000FF)),
    ]);
    greenYellow = await _makePng(200, 400, [
      (const Rect.fromLTWH(0, 0, 200, 200), const Color(0xFF00C000)),
      (const Rect.fromLTWH(0, 200, 200, 200), const Color(0xFFFFFF00)),
    ]);
    dot = await _makePng(400, 200, [
      (const Rect.fromLTWH(180, 80, 40, 40), const Color(0xFF00C000)),
    ]);
  });

  testWidgets('ảnh bìa: kết quả đúng kích thước và tỉ lệ khung', (
    tester,
  ) async {
    await _open(
      tester,
      big,
      shape: ImageCropShape.rectangle,
      aspect: 2,
      outputWidth: 600,
    );
    final out = await _save(tester);
    expect(out.width, 600);
    expect(out.height, 300);
  });

  testWidgets('ảnh bìa: kéo ảnh xuống để căn lại phần trên (chỉ dời dọc)', (
    tester,
  ) async {
    await _open(
      tester,
      greenYellow,
      shape: ImageCropShape.rectangle,
      aspect: 2,
    );

    await tester.drag(find.byType(ImageCropPage), const Offset(0, 700));
    await tester.pump();
    final out = await _save(tester);
    expect(_isGreen(out.at(10, 10)), isTrue, reason: 'mép trên: xanh lá');
    expect(
      _isGreen(out.at(out.width - 10, out.height - 10)),
      isTrue,
      reason: 'kéo xuống hết cỡ thì cả khung là phần trên của ảnh',
    );
  });

  testWidgets('ảnh bìa: kéo lên thì lấy phần dưới của ảnh', (tester) async {
    await _open(
      tester,
      greenYellow,
      shape: ImageCropShape.rectangle,
      aspect: 2,
    );
    await tester.drag(find.byType(ImageCropPage), const Offset(0, -700));
    await tester.pump();
    final out = await _save(tester);
    expect(_isYellow(out.at(10, 10)), isTrue);
    expect(_isYellow(out.at(out.width - 10, out.height - 10)), isTrue);
  });

  testWidgets('ảnh bìa: không kéo thì lấy đúng giữa ảnh', (tester) async {
    await _open(
      tester,
      greenYellow,
      shape: ImageCropShape.rectangle,
      aspect: 2,
    );
    final out = await _save(tester);
    expect(_isGreen(out.at(10, 10)), isTrue, reason: 'nửa trên là xanh lá');
    expect(
      _isYellow(out.at(10, out.height - 10)),
      isTrue,
      reason: 'nửa dưới là vàng',
    );
  });

  testWidgets('ảnh đại diện: ảnh vuông xuất ra 512x512', (tester) async {
    await _open(tester, big, shape: ImageCropShape.circle);
    final out = await _save(tester);
    expect(out.width, 512);
    expect(out.height, 512);
  });

  testWidgets('ảnh đại diện: mặc định lấy giữa ảnh, kéo để đổi vùng', (
    tester,
  ) async {
    await _open(tester, redBlue, shape: ImageCropShape.circle);
    var out = await _save(tester);
    expect(_isRed(out.at(out.width ~/ 10, out.height ~/ 2)), isTrue);
    expect(_isBlue(out.at(out.width * 9 ~/ 10, out.height ~/ 2)), isTrue);
    await _open(tester, redBlue, shape: ImageCropShape.circle);
    await tester.drag(find.byType(ImageCropPage), const Offset(700, 0));
    await tester.pump();
    out = await _save(tester);
    expect(_isRed(out.at(out.width ~/ 10, out.height ~/ 2)), isTrue);
    expect(_isRed(out.at(out.width * 9 ~/ 10, out.height ~/ 2)), isTrue);
    await _open(tester, redBlue, shape: ImageCropShape.circle);
    await tester.drag(find.byType(ImageCropPage), const Offset(-700, 0));
    await tester.pump();
    out = await _save(tester);
    expect(_isBlue(out.at(out.width ~/ 10, out.height ~/ 2)), isTrue);
    expect(_isBlue(out.at(out.width * 9 ~/ 10, out.height ~/ 2)), isTrue);
  });

  testWidgets('phóng to bằng thanh trượt thì chỉ lấy vùng nhỏ ở giữa', (
    tester,
  ) async {
    await _open(tester, dot, shape: ImageCropShape.circle);
    var out = await _save(tester);
    // Chưa phóng: khung phủ cả chiều cao ảnh, góc là nền trắng.
    expect(out.at(8, 8), const Color(0xFFFFFFFF));

    await _open(tester, dot, shape: ImageCropShape.circle);
    await tester.drag(find.byType(Slider), const Offset(1000, 0));
    await tester.pump();
    out = await _save(tester);
    expect(
      _isGreen(out.at(8, 8)),
      isTrue,
      reason: 'phóng to hết cỡ: toàn ô xanh',
    );
    expect(_isGreen(out.at(out.width - 8, out.height - 8)), isTrue);
  });

  testWidgets('kéo hay phóng cỡ nào cũng không để hở mép ảnh', (tester) async {
    await _open(tester, redBlue, shape: ImageCropShape.rectangle, aspect: 2);
    await tester.drag(find.byType(ImageCropPage), const Offset(900, 900));
    await tester.drag(find.byType(Slider), const Offset(-1000, 0));
    await tester.pump();
    final out = await _save(tester);
    for (final p in [
      (0, 0),
      (out.width - 1, 0),
      (0, out.height - 1),
      (out.width - 1, out.height - 1),
    ]) {
      expect(_isOpaque(out.at(p.$1, p.$2)), isTrue, reason: 'góc $p bị hở');
    }
  });

  testWidgets('bấm Hủy thì đóng và không trả ảnh', (tester) async {
    await _open(tester, redBlue, shape: ImageCropShape.circle);
    await tester.tap(find.byTooltip('Hủy'));
    await tester.pumpAndSettle();
    expect(_closed, isTrue);
    expect(_result, isNull);
  });

  testWidgets('ảnh hỏng: báo lỗi và không cho lưu', (tester) async {
    await _open(
      tester,
      Uint8List.fromList([1, 2, 3, 4]),
      shape: ImageCropShape.circle,
    );
    expect(find.textContaining('Không đọc được ảnh'), findsOneWidget);
    final save = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Lưu'),
    );
    expect(save.onPressed, isNull);
  });
}