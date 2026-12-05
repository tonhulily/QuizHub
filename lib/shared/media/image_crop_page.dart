import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/design_system/app_colors.dart';
import '../../core/design_system/app_icons.dart';

enum ImageCropShape {
  circle,
  rectangle,
}

class ImageCropPage extends StatefulWidget {
  final Uint8List bytes;
  final ImageCropShape shape;
  final double aspectRatio;
  final int outputWidth;
  final String title;

  const ImageCropPage({
    super.key,
    required this.bytes,
    required this.shape,
    this.aspectRatio = 1,
    this.outputWidth = 1080,
    this.title = 'Căn ảnh',
  });

  static Future<Uint8List?> open(
    BuildContext context, {
    required Uint8List bytes,
    required ImageCropShape shape,
    double aspectRatio = 1,
    int outputWidth = 1080,
    String title = 'Căn ảnh',
  }) => Navigator.of(context).push<Uint8List>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => ImageCropPage(
        bytes: bytes,
        shape: shape,
        aspectRatio: aspectRatio,
        outputWidth: outputWidth,
        title: title,
      ),
    ),
  );

  @override
  State<ImageCropPage> createState() => _ImageCropPageState();
}

class _ImageCropPageState extends State<ImageCropPage> {
  static const double _maxZoom = 8;
  static const int _maxOutputBytes =
      3500 * 1024; // dưới giới hạn 4MB của server

  ui.Image? _image;
  bool _decodeFailed = false;
  bool _saving = false;
  double _zoom = 1;
  Offset _center = Offset.zero;

  Size _frameSize = Size.zero;

  double _startZoom = 1;
  Offset _startCenter = Offset.zero;
  Offset _startFocal = Offset.zero;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _image = frame.image;
        _center = Offset(frame.image.width / 2, frame.image.height / 2);
      });
    } catch (_) {
      if (mounted) setState(() => _decodeFailed = true);
    }
  }

  double get _aspect =>
      widget.shape == ImageCropShape.circle ? 1 : widget.aspectRatio;

  Rect _frameFor(Size stage) {
    late double w;
    late double h;
    if (widget.shape == ImageCropShape.circle) {
      w = h = math.max(120, math.min(stage.width, stage.height) - 48);
    } else {
      w = math.max(120, stage.width - 32);
      h = w / _aspect;
      final maxH = math.max(80.0, stage.height - 32);
      if (h > maxH) {
        h = maxH;
        w = h * _aspect;
      }
    }
    return Rect.fromCenter(
      center: Offset(stage.width / 2, stage.height / 2),
      width: w,
      height: h,
    );
  }

  double _coverScale(Size frame) {
    final img = _image!;
    return math.max(frame.width / img.width, frame.height / img.height);
  }

  Offset _clampCenter(Offset c, double scale, Size frame) {
    final img = _image!;
    final hw = frame.width / (2 * scale);
    final hh = frame.height / (2 * scale);
    return Offset(
      c.dx.clamp(hw, math.max(hw, img.width - hw)).toDouble(),
      c.dy.clamp(hh, math.max(hh, img.height - hh)).toDouble(),
    );
  }

  void _onScaleStart(ScaleStartDetails d) {
    _startZoom = _zoom;
    _startCenter = _center;
    _startFocal = d.localFocalPoint;
  }

  void _onScaleUpdate(ScaleUpdateDetails d, Rect frame) {
    if (_image == null || _saving) return;
    final cover = _coverScale(frame.size);
    final newZoom = (_startZoom * d.scale).clamp(1.0, _maxZoom).toDouble();
    final s0 = cover * _startZoom;
    final s1 = cover * newZoom;
    final anchor = _startCenter + (_startFocal - frame.center) / s0;
    final next = anchor - (d.localFocalPoint - frame.center) / s1;
    setState(() {
      _zoom = newZoom;
      _center = _clampCenter(next, s1, frame.size);
    });
  }

  void _onPointerSignal(PointerSignalEvent e, Rect frame) {
    if (e is! PointerScrollEvent || _image == null || _saving) return;
    final cover = _coverScale(frame.size);
    final s0 = cover * _zoom;
    final newZoom = (_zoom * math.exp(-e.scrollDelta.dy / 400))
        .clamp(1.0, _maxZoom)
        .toDouble();
    final s1 = cover * newZoom;
    final anchor = _center + (e.localPosition - frame.center) / s0;
    final next = anchor - (e.localPosition - frame.center) / s1;
    setState(() {
      _zoom = newZoom;
      _center = _clampCenter(next, s1, frame.size);
    });
  }

  void _onSlider(double value) {
    if (_image == null || _saving || _frameSize.isEmpty) return;
    final s = _coverScale(_frameSize) * value;
    setState(() {
      _zoom = value;
      _center = _clampCenter(_center, s, _frameSize);
    });
  }

  Future<void> _save() async {
    final img = _image;
    if (img == null || _saving || _frameSize.isEmpty) return;
    setState(() => _saving = true);
    try {
      final scale = _coverScale(_frameSize) * _zoom;
      final src = Rect.fromCenter(
        center: _center,
        width: _frameSize.width / scale,
        height: _frameSize.height / scale,
      );
      var outW = math.min(widget.outputWidth, math.max(256, src.width.round()));
      Uint8List? result;
      for (var attempt = 0; attempt < 4; attempt++) {
        final outH = math.max(1, (outW / _aspect).round());
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawImageRect(
          img,
          src,
          Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
          Paint()
            ..filterQuality = FilterQuality.high
            ..isAntiAlias = true,
        );
        final picture = recorder.endRecording();
        final out = await picture.toImage(outW, outH);
        picture.dispose();
        final data = await out.toByteData(format: ui.ImageByteFormat.png);
        out.dispose();
        if (data == null) throw StateError('encode failed');
        result = data.buffer.asUint8List();
        if (result.length <= _maxOutputBytes) break;
        outW = (outW * 0.75).round(); // quá nặng thì giảm kích thước
      }
      if (mounted) Navigator.of(context).pop(result);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không thể cắt ảnh. Vui lòng thử lại.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ready = _image != null;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            _TopBar(
              title: widget.title,
              saving: _saving,
              canSave: ready,
              onCancel: () => Navigator.of(context).maybePop(),
              onSave: _save,
            ),
            Expanded(child: _buildStage()),
            if (ready) _buildControls(),
          ],
        ),
      ),
    );
  }

  Widget _buildStage() {
    if (_decodeFailed) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Không đọc được ảnh này. Hãy chọn ảnh khác.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }
    final image = _image;
    if (image == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final stage = constraints.biggest;
        final frame = _frameFor(stage);
        _frameSize = frame.size;
        final scale = _coverScale(frame.size) * _zoom;
        final center = _clampCenter(_center, scale, frame.size);
        return Listener(
          onPointerSignal: (e) => _onPointerSignal(e, frame),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onScaleStart: _onScaleStart,
            onScaleUpdate: (d) => _onScaleUpdate(d, frame),
            child: Semantics(
              label: widget.shape == ImageCropShape.circle
                  ? 'Khung căn ảnh đại diện. Kéo để dời ảnh, chụm hai ngón để phóng to.'
                  : 'Khung căn ảnh bìa. Kéo để dời ảnh, chụm hai ngón để phóng to.',
              child: CustomPaint(
                size: stage,
                painter: _CropPainter(
                  image: image,
                  frame: frame,
                  center: center,
                  scale: scale,
                  circle: widget.shape == ImageCropShape.circle,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildControls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Kéo để căn ảnh, chụm hai ngón để phóng to / thu nhỏ',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
          Row(
            children: [
              const Icon(AppIcons.zoomOut, color: Colors.white70, size: 22),
              Expanded(
                child: Slider(
                  value: _zoom,
                  min: 1,
                  max: _maxZoom,
                  activeColor: AppColors.white,
                  inactiveColor: Colors.white24,
                  semanticFormatterCallback: (v) =>
                      'Mức phóng to ${v.toStringAsFixed(1)} lần',
                  onChanged: _saving ? null : _onSlider,
                ),
              ),
              const Icon(AppIcons.zoomIn, color: Colors.white70, size: 22),
            ],
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final String title;
  final bool saving;
  final bool canSave;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  const _TopBar({
    required this.title,
    required this.saving,
    required this.canSave,
    required this.onCancel,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Hủy',
            onPressed: saving ? null : onCancel,
            icon: const Icon(AppIcons.close, color: Colors.white, size: 22),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: saving
                ? const SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    ),
                  )
                : TextButton(
                    onPressed: canSave ? onSave : null,
                    child: const Text(
                      'Lưu',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  final ui.Image image;
  final Rect frame;
  final Offset center;
  final double scale;
  final bool circle;

  const _CropPainter({
    required this.image,
    required this.frame,
    required this.center,
    required this.scale,
    required this.circle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final dst = Rect.fromLTWH(
      frame.center.dx - center.dx * scale,
      frame.center.dy - center.dy * scale,
      image.width * scale,
      image.height * scale,
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      dst,
      Paint()..filterQuality = FilterQuality.medium,
    );

    final hole = Path()
      ..addPath(
        circle
            ? (Path()..addOval(frame))
            : (Path()..addRRect(
                RRect.fromRectAndRadius(frame, const Radius.circular(4)),
              )),
        Offset.zero,
      );
    final dim = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      hole,
    );
    canvas.drawPath(dim, Paint()..color = const Color(0xAA000000));

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white;
    canvas.drawPath(hole, line);

    if (!circle) {
      // Lưới 1/3 giúp căn bố cục như Facebook.
      final grid = Paint()
        ..strokeWidth = 0.8
        ..color = Colors.white38;
      for (var i = 1; i < 3; i++) {
        final x = frame.left + frame.width * i / 3;
        final y = frame.top + frame.height * i / 3;
        canvas.drawLine(Offset(x, frame.top), Offset(x, frame.bottom), grid);
        canvas.drawLine(Offset(frame.left, y), Offset(frame.right, y), grid);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.image != image ||
      old.frame != frame ||
      old.center != center ||
      old.scale != scale ||
      old.circle != circle;
}