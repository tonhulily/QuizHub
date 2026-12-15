import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/component_tokens.dart';
import '../../../core/design_system/design_tokens.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/exam_models.dart';
import '../../../data/repositories/class_repository.dart';
import '../../../di/locator.dart';
import '../../question_bank/cubit/load_cubit.dart';
import '../../question_bank/widgets/qbank_widgets.dart';

class MyClassesView extends StatefulWidget {
  const MyClassesView({super.key});

  @override
  State<MyClassesView> createState() => _MyClassesViewState();
}

class _MyClassesViewState extends State<MyClassesView> {
  late final LoadCubit<List<CourseClassModel>> _cubit =
      LoadCubit<List<CourseClassModel>>(
        () => getIt<ClassRepository>().myClasses(),
      )..load();

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Future<void> _open(CourseClassModel c) async {
    await Navigator.of(context).pushNamed(AppRoutes.classDetail, arguments: c);
    if (mounted) await _cubit.load(silent: true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.backgroundSecondary,
    appBar: AppBar(title: const Text('Lớp của tôi')),
    body:
        BlocBuilder<
          LoadCubit<List<CourseClassModel>>,
          LoadState<List<CourseClassModel>>
        >(
          bloc: _cubit,
          builder: (context, state) {
            final data = state.data;
            if (data == null) {
              return state.status == LoadStatus.failure
                  ? ErrorView(error: state.error, onRetry: _cubit.load)
                  : const LoadingView();
            }
            return RefreshIndicator(
              onRefresh: () => _cubit.load(silent: true),
              child: data.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.6,
                          child: const EmptyView(
                            icon: AppIcons.classGroup,
                            title: 'Bạn chưa được gán lớp nào',
                            message:
                                'Lớp học phần do quản trị viên phân công cho '
                                'giảng viên. Hãy liên hệ quản trị viên để được '
                                'gán lớp, sau đó kéo xuống để tải lại.',
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.zero,
                      itemCount: data.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: ComponentTokens.postGap),
                      itemBuilder: (_, i) => _ClassTile(
                        item: data[i],
                        onTap: () => _open(data[i]),
                      ),
                    ),
            );
          },
        ),
  );
}

class _ClassTile extends StatelessWidget {
  final CourseClassModel item;
  final VoidCallback onTap;

  const _ClassTile({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subject = item.subjectCode ?? item.subjectName;
    return Material(
      color: AppColors.white,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(DesignTokens.spacingMD),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (subject != null)
                      QbankChip(
                        label: subject,
                        icon: AppIcons.subject,
                        color: AppColors.primary700,
                        background: AppColors.primary50,
                      ),
                    const SizedBox(height: 8),
                    Text(
                      'Lớp ${item.classCode}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (item.subjectName != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.subjectName!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      [
                        if (item.semesterName != null) item.semesterName!,
                        '${item.totalStudents} sinh viên',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                AppIcons.chevronRight,
                size: 16,
                color: AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
