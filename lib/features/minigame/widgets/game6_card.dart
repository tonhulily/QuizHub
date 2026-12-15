import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/time_format.dart';
import '../../../data/models/game_models.dart';
import '../view/game6_view.dart';
import 'game_widgets.dart';

class Game6Card extends StatefulWidget {
  const Game6Card({super.key});

  @override
  State<Game6Card> createState() => _Game6CardState();
}

class _Game6CardState extends State<Game6Card> {
  Game6Session? _session;
  bool _submitted = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await Game6View.load();
      if (!mounted) return;
      setState(() {
        _session = data.session;
        _submitted = data.submitted != null;
        _loaded = true;
      });
    } on ApiException {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _open() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const Game6View()));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    final open = s != null && !s.isClosed(DateTime.now());
    final done = s != null && _submitted;
    final description = done
        ? 'Bạn đã nộp bài phiên tuần ${s.weekNumber ?? ''}. Kết quả có sau '
              'khi phiên kết thúc.'
        : open
        ? 'Phiên tuần ${s.weekNumber ?? ''} đang mở'
              '${s.endTime == null ? '' : ' đến ${TimeFormat.dateTime(s.endTime!.toLocal())}'}'
              '. Đoán câu nào do AI tạo, trả lời đúng hết và sớm nhất được '
              'cộng điểm.'
        : 'Xem ít nhất 7 câu hỏi và đoán câu nào do AI tạo. Phiên mở vào Thứ 7 '
              'hàng tuần, mỗi phiên chỉ nộp 1 lần.';
    return GameCard(
      number: 6,
      title: 'Đoán câu hỏi do AI tạo',
      description: description,
      reward: done
          ? 'Đã nộp'
          : open
          ? 'Đang mở'
          : (_loaded ? 'Chưa mở · Thứ 7 hàng tuần' : 'Đang kiểm tra...'),
      icon: AppIcons.quiz,
      color: AppColors.success,
      actionLabel: done
          ? 'Xem bài'
          : open
          ? 'Chơi'
          : 'Xem phiên',
      onTap: _open,
    );
  }
}
