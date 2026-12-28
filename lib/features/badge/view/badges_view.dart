import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/component_tokens.dart';
import '../../../core/utils/time_format.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/badge_models.dart';
import '../../../data/repositories/badge_repository.dart';
import '../../../di/locator.dart';
import '../../question_bank/cubit/load_cubit.dart';
import '../../question_bank/widgets/qbank_widgets.dart';

class _BadgesData {
  final List<BadgeItem> earned;
  final List<BadgeItem> locked;

  const _BadgesData(this.earned, this.locked);
}

class BadgesView extends StatefulWidget {
  final int? userId;

  const BadgesView({super.key, this.userId});

  @override
  State<BadgesView> createState() => _BadgesViewState();
}

class _BadgesViewState extends State<BadgesView> {
  late final LoadCubit<_BadgesData> _cubit = LoadCubit<_BadgesData>(() async {
    final repo = getIt<BadgeRepository>();
    final userId = widget.userId;
    if (userId != null) return _BadgesData(await repo.ofUser(userId), const []);
    final r = await Future.wait([repo.mine(), repo.catalog()]);
    final earnedIds = {for (final b in r[0]) b.badgeId};
    return _BadgesData(r[0], [
      for (final b in r[1])
        if (b.active && !earnedIds.contains(b.badgeId)) b,
    ]);
  })..load();

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.backgroundSecondary,
    appBar: AppBar(title: const Text('Huy hiệu')),
    body: BlocBuilder<LoadCubit<_BadgesData>, LoadState<_BadgesData>>(
      bloc: _cubit,
      builder: (context, state) {
        final data = state.data;
        if (data == null) {
          return state.status == LoadStatus.failure
              ? ErrorView(error: state.error, onRetry: _cubit.load)
              : const LoadingView();
        }
        final own = widget.userId == null;
        return RefreshIndicator(
          onRefresh: () => _cubit.load(silent: true),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _Section(
                title: 'Đã đạt (${data.earned.length})',
                children: data.earned.isEmpty
                    ? [
                        EmptyView(
                          icon: AppIcons.badge,
                          title: own
                              ? 'Bạn chưa có huy hiệu nào'
                              : 'Chưa có huy hiệu nào',
                          compact: true,
                        ),
                      ]
                    : [for (final b in data.earned) _BadgeTile(badge: b)],
              ),
              if (data.locked.isNotEmpty)
                _Section(
                  title: 'Chưa đạt (${data.locked.length})',
                  children: [
                    for (final b in data.locked)
                      _BadgeTile(badge: b, locked: true),
                  ],
                ),
            ],
          ),
        );
      },
    ),
  );
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _Section({required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: ComponentTokens.postGap),
    child: QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}

Color _tierColor(BadgeTier t) => switch (t) {
  BadgeTier.bronze => AppColors.badgeBronze,
  BadgeTier.silver => AppColors.badgeSilver,
  BadgeTier.gold => AppColors.badgeGold,
  BadgeTier.platinum => AppColors.badgePlatinum,
};

class _BadgeTile extends StatelessWidget {
  final BadgeItem badge;
  final bool locked;

  const _BadgeTile({required this.badge, this.locked = false});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = locked ? AppColors.textTertiary : _tierColor(badge.tier);
    final meta = locked
        ? 'Chưa đạt'
        : badge.earnedAt == null
        ? 'Đã đạt'
        : 'Đạt ngày ${TimeFormat.date(badge.earnedAt)}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _BadgeMark(badge: badge, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  badge.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: locked ? AppColors.textSecondary : null,
                  ),
                ),
                if (badge.description.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    badge.description,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    QbankChip(
                      label: badge.tier.label,
                      color: color,
                      background: color.withValues(alpha: 0.12),
                    ),
                    Text(
                      meta,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeMark extends StatelessWidget {
  final BadgeItem badge;
  final Color color;

  const _BadgeMark({required this.badge, required this.color});

  static const double _size = 52;

  @override
  Widget build(BuildContext context) {
    final fallback = Icon(AppIcons.badge, color: color, size: 28);
    final url = badge.imageUrl;
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color, width: 2),
      ),
      alignment: Alignment.center,
      child: url == null
          ? fallback
          : ClipOval(
              child: CachedNetworkImage(
                imageUrl: url,
                width: _size - 12,
                height: _size - 12,
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => fallback,
              ),
            ),
    );
  }
}