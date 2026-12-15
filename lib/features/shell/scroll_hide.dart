import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Ẩn/hiện các thanh trên cùng theo kiểu Facebook.
class ScrollHideController {
  ScrollHideController({
    this.minExtentToHide = 160,
    this.showDelay = const Duration(seconds: 1),
  });

  final Duration showDelay;
  final double minExtentToHide;

  AnimationController? _bars;
  double Function()? _extent;
  double _target = 1;
  bool _hiding = false;
  ScrollPosition? _position;
  double _lastShown = 1;
  bool _sliding = false;
  Duration _backTime = Duration.zero;
  Duration? _lastBack;

  static const _maxGap = Duration(milliseconds: 150);
  double get _shown => _bars?.value ?? 1;
  bool get visible => _shown > 0;

  void show() {
    _resetBack();
    _animateTo(1);
  }

  void reset() {
    _position = null;
    show();
  }

  void _compensate() {
    final bars = _bars!;
    final delta = (bars.value - _lastShown) * (_extent?.call() ?? 0);
    _lastShown = bars.value;
    final position = _position;
    if (!_sliding || position == null || !position.hasPixels) return;
    // Đang ở đầu trang thì cứ để thanh đẩy nội dung xuống.
    final room = position.pixels - position.minScrollExtent;
    if (room > 0) position.correctBy(math.max(delta, -room));
  }

  void _resetBack() {
    _backTime = Duration.zero;
    _lastBack = null;
  }

  void _countBackScroll() {
    if (_shown > 0) return;
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    final last = _lastBack;
    if (last != null && now - last <= _maxGap) _backTime += now - last;
    _lastBack = now;
    if (_backTime >= showDelay) show();
  }

  void _animateTo(double target) {
    final bars = _bars;
    if (bars == null) return;
    if (bars.isAnimating && _target == target) return;
    _target = target;
    if (bars.value != target) {
      _sliding = true;
      bars.animateTo(target, curve: Curves.easeOut);
    }
  }

  double consume(double offset, ScrollMetrics metrics) {
    final bars = _bars;
    final extent = _extent?.call() ?? 0;
    if (bars == null || extent <= 0 || offset == 0) return 0;
    if (metrics.axis != Axis.vertical) return 0;

    _hiding = offset < 0;
    if (!_hiding && bars.value == 0) return 0;
    final hidden = (1 - bars.value) * extent;
    if (_hiding) {
      final scrollable =
          metrics.maxScrollExtent - metrics.minScrollExtent + hidden;
      if (scrollable <= minExtentToHide) return 0;
    }

    final used = math.min(offset.abs(), _hiding ? extent - hidden : hidden);
    if (used <= 0) return 0;
    _sliding = false; 
    bars.value += (_hiding ? -used : used) / extent;
    return _hiding ? -used : used;
  }

  void _settle() {
    if (_shown <= 0 || _shown >= 1 || (_bars?.isAnimating ?? false)) return;
    _animateTo(_hiding && _shown < 0.75 ? 0 : 1);
  }

  bool handle(ScrollNotification notification) {
    final metrics = notification.metrics;
    if (metrics.axis != Axis.vertical) return false;

    final context = notification.context;
    if (context != null) {
      _position = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
    }

    if (notification is ScrollEndNotification) {
      metrics.pixels <= metrics.minScrollExtent ? show() : _settle();
    } else if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta < 0) {
        _countBackScroll();
      } else if (delta > 0) {
        _resetBack();
      }
      if (notification.dragDetails == null &&
          metrics.pixels > metrics.minScrollExtent) {
        _settle();
      }
    }
    return false;
  }
}

class ScrollHideArea extends StatelessWidget {
  const ScrollHideArea({
    super.key,
    required this.controller,
    required this.child,
  });

  final ScrollHideController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final behavior = ScrollConfiguration.of(context);
    return ScrollConfiguration(
      behavior: behavior.copyWith(
        physics: _CollapsePhysics(
          controller,
          parent: behavior.getScrollPhysics(context),
        ),
      ),
      child: NotificationListener<ScrollNotification>(
        onNotification: controller.handle,
        child: child,
      ),
    );
  }
}

class _CollapsePhysics extends ScrollPhysics {
  const _CollapsePhysics(this.controller, {super.parent});

  final ScrollHideController controller;

  @override
  _CollapsePhysics applyTo(ScrollPhysics? ancestor) =>
      _CollapsePhysics(controller, parent: buildParent(ancestor));

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    final rest = offset - controller.consume(offset, position);
    return rest == 0 ? 0 : super.applyPhysicsToUserOffset(position, rest);
  }
}

class CollapsibleBars extends StatefulWidget {
  const CollapsibleBars({
    super.key,
    required this.controller,
    required this.child,
    this.duration = const Duration(milliseconds: 200),
  });

  final ScrollHideController controller;
  final Widget child;
  final Duration duration;

  @override
  State<CollapsibleBars> createState() => _CollapsibleBarsState();
}

class _CollapsibleBarsState extends State<CollapsibleBars>
    with SingleTickerProviderStateMixin {
  final _childKey = GlobalKey();
  late final AnimationController _bars = AnimationController(
    vsync: this,
    value: 1,
    duration: widget.duration,
  );

  @override
  void initState() {
    super.initState();
    _attach();
  }

  void _attach() {
    _bars.addListener(widget.controller._compensate);
    widget.controller
      .._bars = _bars
      .._lastShown = _bars.value
      .._extent = () => _childKey.currentContext?.size?.height ?? 0;
  }

  @override
  void didUpdateWidget(CollapsibleBars oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _bars.removeListener(oldWidget.controller._compensate);
      _attach();
    }
  }

  @override
  void dispose() {
    if (widget.controller._bars == _bars) {
      widget.controller
        .._bars = null
        .._extent = null
        .._position = null;
    }
    _bars.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _bars,
      child: RepaintBoundary(key: _childKey, child: widget.child),
      builder: (context, child) => ClipRect(
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: _bars.value,
          child: ExcludeSemantics(excluding: _bars.value == 0, child: child),
        ),
      ),
    );
  }
}