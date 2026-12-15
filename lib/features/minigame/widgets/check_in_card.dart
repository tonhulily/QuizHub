import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../data/models/game_models.dart';
import '../../../data/repositories/game_repository.dart';
import '../../../di/locator.dart';
import '../../question_bank/widgets/qbank_widgets.dart';

class CheckInCard extends StatefulWidget {
  const CheckInCard({super.key});

  @override
  State<CheckInCard> createState() => _CheckInCardState();
}

class _CheckInCardState extends State<CheckInCard> with WidgetsBindingObserver {
  CheckInStatus? _status;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final s = await getIt<GameRepository>().checkInStatus();
      if (!mounted) return;
      setState(() {
        _status = s;
        _loading = false;
      });
    } on ApiException {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _checkIn() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final r = await AppFeedback.withLoading(
        () => getIt<GameRepository>().checkIn(),
      );
      if (!mounted) return;
      setState(() {
        _status = CheckInStatus(
          currentStreak: r.currentStreak,
          checkedInToday: true,
          lastCheckInDate: DateTime.now(),
        );
      });
      final balance = r.coinBalance == null
          ? ''
          : ' · Số dư ${formatPoints(r.coinBalance!)} xu';
      AppFeedback.success(
        context,
        'Điểm danh thành công! +${formatPoints(r.coinEarned)} xu · '
        'Chuỗi ${r.currentStreak} ngày$balance',
      );
    } on ApiException catch (e) {
      await _load(silent: true);
      if (!mounted) return;
      if (_status?.checkedInToday ?? false) {
        AppFeedback.info(context, 'Hôm nay bạn đã điểm danh rồi.');
      } else {
        AppFeedback.error(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = _status;
    final Widget action;
    final String subtitle;
    if (s == null) {
      subtitle = _loading
          ? 'Đang tải...'
          : 'Không tải được trạng thái điểm danh.';
      action = _loading
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : AppButton(
              label: 'Thử lại',
              expand: false,
              small: true,
              variant: AppButtonVariant.outline,
              onPressed: _load,
            );
    } else {
      subtitle = s.currentStreak > 0
          ? 'Chuỗi hiện tại: ${s.currentStreak} ngày liên tiếp'
          : 'Điểm danh mỗi ngày để tạo chuỗi và nhận xu.';
      action = AppButton(
        label: s.checkedInToday ? 'Đã điểm danh' : 'Điểm danh +1 xu',
        expand: false,
        small: true,
        loading: _busy,
        onPressed: s.checkedInToday ? null : _checkIn,
      );
    }
    return QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.warningDark.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(AppIcons.bolt, color: AppColors.warningDark),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Điểm danh hằng ngày',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(alignment: Alignment.centerRight, child: action),
        ],
      ),
    );
  }
}
