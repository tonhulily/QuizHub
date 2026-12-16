import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/fb_widgets.dart';
import '../../../data/models/session_models.dart';
import '../../../data/models/subject_model.dart';
import '../../../data/repositories/subject_repository.dart';
import '../../../data/repositories/submission_repository.dart';
import '../../../di/locator.dart';
import '../cubit/submission_form_cubit.dart';
import '../import/question_import_ui.dart';
import '../widgets/qbank_widgets.dart';
import 'import_review_view.dart';
import '../widgets/question_editor.dart';

/// Tạo phiên đề xuất mới ([initial] null) hoặc sửa phiên còn chờ duyệt.
/// Lưu xong `pop(true)`.
class SubmissionFormView extends StatelessWidget {
  final SubmissionDetail? initial;
  const SubmissionFormView({super.key, this.initial});

  @override
  Widget build(BuildContext context) {
    final d = initial;
    return BlocProvider(
      create: (_) => SubmissionFormCubit(
        getIt<SubmissionRepository>(),
        getIt<SubjectRepository>(),
        sessionId: d?.sessionId,
        currentClass: d?.courseClassId == null
            ? null
            : EnrolledCourseClass(
                courseClassId: d!.courseClassId!,
                classCode: d.classCode ?? '',
                subjectId: d.subjectId ?? 0,
                subjectCode: d.subjectCode ?? '',
                subjectName: d.subjectName ?? 'Môn học',
                semesterName: d.semesterName,
              ),
      )..loadClasses(),
      child: _Form(initial: d),
    );
  }
}

class _Form extends StatefulWidget {
  final SubmissionDetail? initial;
  const _Form({required this.initial});

  @override
  State<_Form> createState() => _FormState();
}

class _FormState extends State<_Form> {
  late final _title = TextEditingController(text: widget.initial?.title);
  late final _content = TextEditingController(text: widget.initial?.content);
  late final _source = TextEditingController(text: widget.initial?.sourceUrl);
  late int? _classId = widget.initial?.courseClassId;
  late final List<QuestionEditor> _questions = [
    for (final q in widget.initial?.questions ?? const <SubmissionQuestion>[])
      QuestionEditor.from(q),
    if (widget.initial == null) QuestionEditor(),
  ];

  /// Lỗi nhập liệu đang hiển thị (viền đỏ + dòng báo ngay tại ô đó).
  DraftIssue? _issue;
  final _classKey = GlobalKey();
  final _titleKey = GlobalKey();
  final _sourceKey = GlobalKey();
  final _questionsKey = GlobalKey();

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    _source.dispose();
    for (final q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  SessionDraft _draft() => SessionDraft(
    courseClassId: _classId ?? 0,
    title: _title.text,
    content: _content.text,
    sourceUrl: _source.text,
    questions: [for (final q in _questions) q.toDraft()],
  );

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final draft = _draft();
    final issue = checkSessionDraft(draft);
    if (issue != null) {
      _showIssue(issue);
      return;
    }
    setState(() => _issue = null);
    final error = await context.read<SubmissionFormCubit>().submit(draft);
    if (!mounted) return;
    if (error != null) {
      AppFeedback.error(context, error);
    } else {
      Navigator.of(context).pop(true);
    }
  }

  /// Đánh dấu ô lỗi rồi cuộn tới đó (sau khi khung hình mới đã dựng xong).
  void _showIssue(DraftIssue issue) {
    setState(() => _issue = issue);
    final key = switch (issue.field) {
      DraftField.courseClass => _classKey,
      DraftField.title => _titleKey,
      DraftField.source => _sourceKey,
      DraftField.questions => _questionsKey,
      final f => _questions[issue.question!].anchorOf(f),
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = key.currentContext;
      if (ctx == null || !ctx.mounted) return;
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.2,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  /// Đang báo lỗi mà người dùng sửa thì kiểm tra lại: hết lỗi ở ô đó thì bỏ
  /// viền đỏ (lỗi ở ô khác sẽ báo ở lần bấm Gửi sau).
  void _edited() {
    final old = _issue;
    if (old == null) return;
    final now = checkSessionDraft(_draft());
    final next = old.sameSpot(now) ? now : null;
    if (next != old) setState(() => _issue = next);
  }

  /// Lỗi của ô thông tin phiên [f] (không thuộc câu hỏi nào).
  String? _errorOf(DraftField f) {
    final i = _issue;
    return i != null && i.field == f && i.question == null ? i.message : null;
  }

  Future<void> _removeQuestion(int i) async {
    final q = _questions[i];
    final hasText = q.content.text.trim().isNotEmpty;
    if (hasText) {
      final ok = await showConfirmDialog(
        context,
        title: 'Xoá câu ${i + 1}?',
        message: 'Nội dung câu hỏi này sẽ bị bỏ.',
        confirmLabel: 'Xoá',
        destructive: true,
      );
      if (!ok || !mounted) return;
    }
    setState(() => _questions.removeAt(i).dispose());
    _edited();
  }

  void _addQuestion() {
    if (_questions.length >= SubmissionLimits.maxQuestions) {
      AppFeedback.info(
        context,
        'Mỗi phiên tối đa ${SubmissionLimits.maxQuestions} câu hỏi.',
      );
      return;
    }
    setState(() => _questions.add(QuestionEditor()));
  }

  /// Đọc câu hỏi từ file .txt rồi mở màn duyệt từng câu. Câu đã soạn tay
  /// (không trống) được gửi kèm. Gửi thành công ở màn duyệt thì đóng form.
  Future<void> _importFromTxt() async {
    FocusScope.of(context).unfocus();
    var issue = checkSourceUrl(_source.text);
    for (var i = 0; issue == null && i < _questions.length; i++) {
      if (!_questions[i].isBlank) {
        issue = checkQuestionDraft(_questions[i].toDraft(), i);
      }
    }
    if (issue != null) {
      _showIssue(issue);
      AppFeedback.errorMessage(
        context,
        '${issue.message} Hãy sửa trước khi import.',
      );
      return;
    }
    final result = await pickAndParseQuestionFile(context);
    if (result == null || !mounted) return;
    final kept = _questions.where((q) => !q.isBlank).toList();
    final total = kept.length + result.questions.length;
    if (total > SubmissionLimits.maxQuestions) {
      final room = SubmissionLimits.maxQuestions - kept.length;
      await showImportError(
        context,
        'File có ${result.questions.length} câu hợp lệ, vượt giới hạn '
        '${SubmissionLimits.maxQuestions} câu/phiên'
        '${kept.isNotEmpty ? ' (phiên đang có ${kept.length} câu, chỉ thêm được $room câu)' : ''}. '
        'Hãy bớt câu trong file rồi thử lại.',
      );
      return;
    }
    await showImportSuccess(context, count: result.questions.length);
    if (!mounted) return;
    final cubit = context.read<SubmissionFormCubit>();
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: ImportReviewView(
            questions: result.questions,
            courseClassId: _classId,
            title: _title.text,
            content: _content.text,
            sourceUrl: _source.text,
            extraQuestions: [for (final q in kept) q.toDraft()],
          ),
        ),
      ),
    );
    if (sent == true && mounted) Navigator.of(context).pop(true);
  }

  /// Hỏi lại trước khi bỏ form đang nhập dở.
  Future<void> _confirmLeave() async {
    final dirty =
        _title.text.trim().isNotEmpty ||
        _questions.any((q) => q.content.text.trim().isNotEmpty);
    if (dirty) {
      final ok = await showConfirmDialog(
        context,
        title: 'Bỏ thay đổi?',
        message: 'Những gì bạn vừa nhập sẽ không được lưu.',
        confirmLabel: 'Bỏ',
        destructive: true,
      );
      if (!ok) return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.initial != null;
    final saving = context.select<SubmissionFormCubit, bool>(
      (c) => c.state.saving,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !saving) _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: AppColors.backgroundSecondary,
        appBar: AppBar(
          title: Text(isEdit ? 'Sửa phiên đề xuất' : 'Đề xuất câu hỏi'),
          actions: [
            if (!isEdit)
              IconButton(
                tooltip: 'Import từ file .txt',
                icon: const Icon(Icons.upload_file),
                onPressed: saving ? null : _importFromTxt,
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton(
                onPressed: saving ? null : _submit,
                child: Text(isEdit ? 'Lưu' : 'Gửi'),
              ),
            ),
          ],
        ),
        body: GestureDetector(
          onTap: () => FocusScope.of(context).unfocus(),
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.only(bottom: 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                QbankBlock(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CourseClassPicker(
                        key: _classKey,
                        value: _classId,
                        errorText: _errorOf(DraftField.courseClass),
                        onChanged: (id) {
                          setState(() => _classId = id);
                          _edited();
                        },
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        key: _titleKey,
                        controller: _title,
                        label: 'Tiêu đề phiên *',
                        hint: 'VD: Ôn tập chương 3 - Cây nhị phân',
                        maxLength: SubmissionLimits.maxTitleLength,
                        errorText: _errorOf(DraftField.title),
                        onChanged: (_) => _edited(),
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _content,
                        label: 'Mô tả (tuỳ chọn)',
                        maxLines: 3,
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        key: _sourceKey,
                        controller: _source,
                        label: 'Link nguồn tham khảo (tuỳ chọn)',
                        keyboardType: TextInputType.url,
                        errorText: _errorOf(DraftField.source),
                        onChanged: (_) => _edited(),
                      ),
                    ],
                  ),
                ),
                for (var i = 0; i < _questions.length; i++) ...[
                  const SectionGap(),
                  QuestionEditorCard(
                    key: ObjectKey(_questions[i]),
                    index: i,
                    editor: _questions[i],
                    issue: _issue?.question == i ? _issue : null,
                    canRemove: _questions.length > 1,
                    onRemove: () => _removeQuestion(i),
                    onChanged: () {
                      if (!mounted) return;
                      setState(() {});
                      _edited();
                    },
                    onEdited: _edited,
                  ),
                ],
                const SectionGap(),
                QbankBlock(
                  key: _questionsKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_errorOf(DraftField.questions) case final m?) ...[
                        DraftErrorLine(m),
                        const SizedBox(height: 8),
                      ],
                      AppButton(
                        label: 'Thêm câu hỏi',
                        icon: AppIcons.add,
                        variant: AppButtonVariant.outline,
                        onPressed: _addQuestion,
                      ),
                      const SizedBox(height: 12),
                      if (!isEdit) ...[
                        AppButton(
                          label: 'Import từ file .txt',
                          icon: Icons.upload_file,
                          variant: AppButtonVariant.outline,
                          onPressed: saving ? null : _importFromTxt,
                        ),
                        Center(
                          child: TextButton(
                            onPressed: () => showImportFormatSheet(context),
                            child: const Text('Xem định dạng mẫu'),
                          ),
                        ),
                        const SizedBox(height: 4),
                      ] else
                        const SizedBox(height: 12),
                      AppButton(
                        label: isEdit ? 'Lưu thay đổi' : 'Gửi đề xuất',
                        loading: saving,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Phiên sẽ ở trạng thái "Chờ duyệt". Bạn chỉ sửa hoặc xoá '
                        'được khi giảng viên chưa mở duyệt.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
