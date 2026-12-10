import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/design_tokens.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/user_avatar.dart';
import '../../../data/models/class_models.dart';
import '../../../data/models/exam_models.dart';
import '../../../data/repositories/class_repository.dart';
import '../../../di/locator.dart';
import '../../question_bank/cubit/load_cubit.dart';
import '../../question_bank/widgets/qbank_widgets.dart';

class ClassDetailView extends StatefulWidget {
  final CourseClassModel courseClass;

  const ClassDetailView({super.key, required this.courseClass});

  @override
  State<ClassDetailView> createState() => _ClassDetailViewState();
}

class _ClassDetailViewState extends State<ClassDetailView> {
  late final LoadCubit<List<ClassStudent>> _cubit =
      LoadCubit<List<ClassStudent>>(
        () =>
            getIt<ClassRepository>().students(widget.courseClass.courseClassId),
      )..load();

  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    _cubit.close();
    super.dispose();
  }

  Future<void> _add() async {
    final result = await showModalBottomSheet<AssignResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          _AddStudentsSheet(courseClassId: widget.courseClass.courseClassId),
    );
    if (result == null || !mounted) return;
    await _cubit.load(silent: true);
    if (!mounted) return;
    if (result.notFoundCodes.isEmpty) {
      AppFeedback.success(context, result.summary);
    } else {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Kết quả thêm sinh viên'),
          content: Text(result.summary),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Đóng'),
            ),
          ],
        ),
      );
    }
  }

  List<Widget> _studentRows(List<ClassStudent> data) {
    final shown = filterStudents(data, _search.text);
    if (shown.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: EmptyView(
            icon: AppIcons.search,
            title: 'Không có sinh viên phù hợp',
            message: 'Thử tên, MSSV hoặc email khác.',
            compact: true,
          ),
        ),
      ];
    }
    return [
      if (_search.text.trim().isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            DesignTokens.spacingMD,
            0,
            DesignTokens.spacingMD,
            6,
          ),
          child: Text(
            '${shown.length}/${data.length} sinh viên',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      for (final s in shown) _StudentTile(student: s),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.courseClass;
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppColors.backgroundSecondary,
      appBar: AppBar(title: Text('Lớp ${c.classCode}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _add,
        icon: const Icon(AppIcons.add),
        label: const Text('Thêm sinh viên'),
      ),
      body:
          BlocBuilder<
            LoadCubit<List<ClassStudent>>,
            LoadState<List<ClassStudent>>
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
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 88),
                  children: [
                    QbankBlock(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.subjectName ?? 'Lớp ${c.classCode}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (c.subjectCode != null) c.subjectCode!,
                              'Lớp ${c.classCode}',
                              if (c.semesterName != null) c.semesterName!,
                            ].join(' · '),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 8),
                          QbankChip(
                            label: '${data.length} sinh viên',
                            icon: AppIcons.classGroup,
                            color: AppColors.primary700,
                            background: AppColors.primary50,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (data.isNotEmpty)
                      _SearchBox(
                        controller: _search,
                        onChanged: () => setState(() {}),
                      ),
                    if (data.isEmpty)
                      SizedBox(
                        height: 320,
                        child: EmptyView(
                          icon: AppIcons.classGroup,
                          title: 'Lớp chưa có sinh viên',
                          message:
                              'Sinh viên được hệ thống gán vào lớp sẽ hiện ở '
                              'đây. Có thể bổ sung thêm theo MSSV.',
                          action: AppButton(
                            label: 'Thêm sinh viên',
                            expand: false,
                            small: true,
                            onPressed: _add,
                          ),
                        ),
                      )
                    else
                      ..._studentRows(data),
                  ],
                ),
              );
            },
          ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  final TextEditingController controller;
  final VoidCallback onChanged;

  const _SearchBox({required this.controller, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
    color: AppColors.white,
    padding: const EdgeInsets.all(DesignTokens.spacingMD),
    child: TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: 'Tìm theo tên, MSSV hoặc email...',
        prefixIcon: const Icon(AppIcons.search),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Xoá tìm kiếm',
                icon: const Icon(AppIcons.close, size: 18),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              ),
      ),
    ),
  );
}

class _StudentTile extends StatelessWidget {
  final ClassStudent student;
  const _StudentTile({required this.student});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      color: AppColors.white,
      padding: const EdgeInsets.symmetric(
        horizontal: DesignTokens.spacingMD,
        vertical: 10,
      ),
      child: Row(
        children: [
          UserAvatar(name: student.fullName, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  student.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  [
                    student.studentCode,
                    if (student.email != null) student.email!,
                  ].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AddStudentsSheet extends StatefulWidget {
  final int courseClassId;

  const _AddStudentsSheet({required this.courseClassId});

  @override
  State<_AddStudentsSheet> createState() => _AddStudentsSheetState();
}

class _AddStudentsSheetState extends State<_AddStudentsSheet> {
  final _input = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  List<String> get _codes => parseStudentCodes(_input.text);

  Future<void> _submit() async {
    final codes = _codes;
    if (codes.isEmpty || _saving) return;
    setState(() => _saving = true);
    try {
      final result = await getIt<ClassRepository>().addStudents(
        widget.courseClassId,
        codes,
      );
      if (mounted) Navigator.pop(context, result);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        AppFeedback.error(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = _codes.length;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        DesignTokens.spacingMD,
        0,
        DesignTokens.spacingMD,
        DesignTokens.spacingMD + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Thêm sinh viên vào lớp',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Nhập MSSV, cách nhau bằng dấu cách, dấu phẩy hoặc xuống dòng.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _input,
              minLines: 3,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                hintText: '20235184\n20235185, 20235186',
              ),
            ),
            const SizedBox(height: 4),
            Text(
              count == 0 ? 'Chưa nhập MSSV nào' : '$count MSSV',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: count == 0 ? 'Thêm sinh viên' : 'Thêm $count sinh viên',
              loading: _saving,
              onPressed: count == 0 ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
