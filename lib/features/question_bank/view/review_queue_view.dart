import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/bloc/paged_cubit.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/component_tokens.dart';
import '../../../core/design_system/design_tokens.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/utils/time_format.dart';
import '../../../core/widgets/paged_list.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/review_models.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../di/locator.dart';
import '../widgets/qbank_widgets.dart';

class ReviewQueueView extends StatefulWidget {
  const ReviewQueueView({super.key});

  @override
  State<ReviewQueueView> createState() => _ReviewQueueViewState();
}

class _ReviewQueueViewState extends State<ReviewQueueView> {
  late final PagedCubit<ReviewSession> _cubit = PagedCubit<ReviewSession>(
    (after) => getIt<ReviewRepository>().reviewable(after: after),
  )..load();

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Future<void> _open(ReviewSession s) async {
    await Navigator.of(context).pushNamed(AppRoutes.qbankReview, arguments: s);
    // Duyệt xong hoặc mới mở thì trạng thái phiên đã đổi
    if (mounted) _cubit.refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.backgroundSecondary,
    appBar: AppBar(title: const Text('Duyệt phiên đề xuất')),
    body: BlocProvider.value(
      value: _cubit,
      child: PagedListView<ReviewSession>(
        padding: EdgeInsets.zero,
        itemSpacing: ComponentTokens.postGap,
        emptyView: const EmptyView(
          icon: AppIcons.inbox,
          title: 'Không có phiên nào chờ duyệt',
          message: 'Phiên sinh viên đề xuất ở lớp bạn phụ trách sẽ hiện ở đây.',
        ),
        itemBuilder: (context, s) =>
            _ReviewSessionTile(session: s, onTap: () => _open(s)),
      ),
    ),
  );
}

class _ReviewSessionTile extends StatelessWidget {
  final ReviewSession session;
  final VoidCallback onTap;

  const _ReviewSessionTile({required this.session, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = session;
    final classInfo = [
      if (s.classCode != null) 'Lớp ${s.classCode}',
      if (s.semesterName != null) s.semesterName!,
    ].join(' · ');
    final meta = [
      if (s.authorName != null) s.authorName!,
      if (s.createdAt != null) TimeFormat.ago(s.createdAt),
    ].join(' · ');

    return Material(
      color: AppColors.white,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.spacingMD),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if ((s.subjectCode ?? s.subjectName) != null)
                    QbankChip(
                      label: s.subjectCode ?? s.subjectName!,
                      icon: AppIcons.subject,
                      color: AppColors.primary700,
                      background: AppColors.primary50,
                    ),
                  SessionStatusChip(status: s.status),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                s.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (classInfo.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  classInfo,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      meta,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                  const Icon(
                    AppIcons.chevronRight,
                    size: 16,
                    color: AppColors.textTertiary,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
