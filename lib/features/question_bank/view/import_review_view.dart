import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/fb_widgets.dart';
import '../../../data/models/session_models.dart';
import '../../../data/models/subject_model.dart';
import '../../../data/repositories/subject_repository.dart';
import '../../../di/locator.dart';
import '../cubit/submission_form_cubit.dart';
import '../import/question_txt_parser.dart';
import '../widgets/qbank_widgets.dart';
import '../widgets/question_editor.dart';

/// Trạng thái duyệt của một câu đọc từ file (chỉ ở phía app, chưa gửi gì).
enum ImportReviewStatus {
  pending('Chưa duyệt'),
  approved('Đã duyệt'),
  skipped('Đã bỏ');

  final String label;
  const ImportReviewStatus(this.label);
}

class _Item {
  QuestionEditor editor;
  ImportReviewStatus status = ImportReviewStatus.pending;

  /// Đang mở sửa nội dung / phương án.
  bool editing = false;

  /// Người đề xuất đã sửa nội dung câu này.
  bool edited = false;

  /// Bản trước khi bấm "Sửa" (để huỷ sửa).
  QuestionDraft? snapshot;

  /// Lỗi nhập liệu khi bấm Duyệt.
  DraftIssue? issue;

  _Item(this.editor);
}

/// Màn duyệt từng câu import từ file .txt trước khi gửi
/// (`POST /sessions/propose`). Cần [SubmissionFormCubit] ở trên cây widget
/// (dùng chung danh sách lớp và hàm gửi của màn tạo phiên).
///
/// Gửi thành công thì `pop(true)`.
class ImportReviewView extends StatefulWidget {
  final List<ParsedQuestion> questions;

  /// Thông tin phiên đã nhập ở màn tạo phiên (sửa tiếp được ở đây).
  final int? courseClassId;
  final String title;
  final String? content;
  final String? sourceUrl;

  /// Câu đã soạn tay ở màn tạo phiên: gửi kèm, đứng trước các câu import.
  final List<QuestionDraft> extraQuestions;

  const ImportReviewView({
    super.key,
    required this.questions,
    this.courseClassId,
    this.title = '',
    this.content,
    this.sourceUrl,
    this.extraQuestions = const [],
  });

  @override
  State<ImportReviewView> createState() => _ImportReviewViewState();
}

class _ImportReviewViewState extends State<ImportReviewView> {
  late final List<_Item> _items = [
    for (final q in widget.questions) _Item(QuestionEditor.imported(q)),
  ];
  late final _title = TextEditingController(text: widget.title);
  late int? _classId = widget.courseClassId;
  int _current = 0;
  int? _subjectId;
  List<SubjectTopic> _topics = const [];
  bool _topicsLoading = false;
  bool _topicsFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadTopics());
  }

  Future<void> _loadTopics() async {
    if (!mounted) return;
    final subjectId = context
        .read<SubmissionFormCubit>()
        .state
        .classes
        .where((c) => c.courseClassId == _classId)
        .firstOrNull
        ?.subjectId;
    if (subjectId == _subjectId && !_topicsFailed) return;
    final hadTopic = _items.any((i) => i.editor.topicId != null);
    setState(() {
      _subjectId = subjectId;
      _topics = const [];
      _topicsFailed = false;
      _topicsLoading = subjectId != null;
      for (final i in _items) {
        i.editor.topicId = null;
      }
    });
    if (hadTopic) {
      AppFeedback.info(context, 'Đã bỏ chủ đề đã chọn vì đổi môn.');
    }
    if (subjectId == null) return;
    try {
      final topics = await getIt<SubjectRepository>().topics(subjectId);
      if (!mounted || subjectId != _subjectId) return;
      setState(() {
        _topics = topics;
        _topicsLoading = false;
      });
    } catch (_) {
      if (!mounted || subjectId != _subjectId) return;
      setState(() {
        _topicsFailed = true;
        _topicsLoading = false;
      });
    }
  }

  Widget? _topicField(_Item item) {
    if (_topicsFailed) {
      return Row(
        children: [
          const Expanded(child: Text('Không tải được danh sách chủ đề.')),
          TextButton(onPressed: _loadTopics, child: const Text('Thử lại')),
        ],
      );
    }
    final ready = _subjectId != null && !_topicsLoading;
    if (ready && _topics.isEmpty) return null;
    return DropdownButtonFormField<int?>(
      key: ValueKey((item.editor, item.editor.topicId, _topics.length)),
      initialValue: ready ? item.editor.topicId : null,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Chủ đề (tuỳ chọn)'),
      disabledHint: Text(
        _subjectId == null ? 'Chọn lớp học phần trước' : 'Đang tải chủ đề...',
      ),
      items: [
        if (ready)
          const DropdownMenuItem(value: null, child: Text('Không chọn')),
        for (final t in _topics)
          DropdownMenuItem(
            value: t.id,
            child: Text(t.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: ready
          ? (id) => setState(() => item.editor.topicId = id)
          : null,
    );
  }

  @override
  void dispose() {
    _title.dispose();
    for (final i in _items) {
      i.editor.dispose();
    }
    super.dispose();
  }

  int _count(ImportReviewStatus s) => _items.where((i) => i.status == s).length;
  int get _pending => _count(ImportReviewStatus.pending);
  int get _approved => _count(ImportReviewStatus.approved);
  int get _total => widget.extraQuestions.length + _approved;

  /// Lý do chưa gửi được (rỗng = gửi được).
  List<String> get _blockers => [
    if (_pending > 0) 'Còn $_pending câu chưa duyệt.',
    if (_classId == null) 'Chưa chọn lớp học phần.',
    if (_title.text.trim().isEmpty) 'Chưa nhập tiêu đề phiên.',
    if (_pending == 0 && _total < SubmissionLimits.minQuestions)
      'Phiên cần ít nhất ${SubmissionLimits.minQuestions} câu '
          '(hiện có $_total câu được duyệt).',
  ];

  /// Câu chưa duyệt tiếp theo sau [from] (vòng lại từ đầu), null nếu hết.
  int? _nextPending(int from) {
    for (var k = 1; k <= _items.length; k++) {
      final i = (from + k) % _items.length;
      if (_items[i].status == ImportReviewStatus.pending) return i;
    }
    return null;
  }

  void _goTo(int i) {
    FocusScope.of(context).unfocus();
    setState(() => _current = i.clamp(0, _items.length - 1));
  }

  void _jumpToPending() {
    final n = _nextPending(_current);
    if (n == null) {
      AppFeedback.info(context, 'Đã duyệt hết các câu.');
    } else {
      _goTo(n);
    }
  }

  /// Sau khi duyệt / bỏ: tới câu chưa duyệt kế tiếp (nếu còn).
  void _advance() {
    final n = _nextPending(_current);
    if (n != null) _current = n;
  }

  void _approve() {
    FocusScope.of(context).unfocus();
    final item = _items[_current];
    final issue = checkQuestionDraft(item.editor.toDraft(), _current);
    if (issue != null) {
      setState(() {
        item.issue = issue;
        // Lỗi ở nội dung / phương án: mở sửa để người dùng chữa
        if (!item.editing &&
            const {
              DraftField.content,
              DraftField.options,
              DraftField.correct,
            }.contains(issue.field)) {
          item.snapshot = item.editor.toDraft();
          item.editing = true;
        }
      });
      AppFeedback.errorMessage(context, issue.message);
      return;
    }
    setState(() {
      if (item.editing) item.edited = true;
      item
        ..status = ImportReviewStatus.approved
        ..editing = false
        ..snapshot = null
        ..issue = null;
      _advance();
    });
  }

  void _startEdit() => setState(() {
    final item = _items[_current];
    item
      ..snapshot = item.editor.toDraft()
      ..editing = true
      ..status = ImportReviewStatus.pending;
  });

  /// Huỷ sửa: trả câu về bản trước khi bấm "Sửa".
  void _cancelEdit() {
    FocusScope.of(context).unfocus();
    setState(() => _restore(_items[_current]));
  }

  void _restore(_Item item) {
    final snap = item.snapshot;
    if (snap != null) {
      item.editor.dispose();
      item.editor = QuestionEditor.fromDraft(snap);
      if (!_topics.any((t) => t.id == item.editor.topicId)) {
        item.editor.topicId = null;
      }
    }
    item
      ..snapshot = null
      ..editing = false
      ..issue = null;
  }

  void _skip() {
    FocusScope.of(context).unfocus();
    setState(() {
      final item = _items[_current];
      if (item.editing) _restore(item);
      item
        ..status = ImportReviewStatus.skipped
        ..issue = null;
      _advance();
    });
  }

  void _undo() => setState(() {
    _items[_current].status = ImportReviewStatus.pending;
  });

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_blockers.isNotEmpty) return;
    final draft = SessionDraft(
      courseClassId: _classId ?? 0,
      title: _title.text,
      content: widget.content,
      sourceUrl: widget.sourceUrl,
      questions: [
        ...widget.extraQuestions,
        for (final i in _items)
          if (i.status == ImportReviewStatus.approved) i.editor.toDraft(),
      ],
    );
    final error = await context.read<SubmissionFormCubit>().submit(draft);
    if (!mounted) return;
    if (error != null) {
      // Giữ nguyên mọi câu và trạng thái để gửi lại
      AppFeedback.error(context, error);
      return;
    }
    AppFeedback.success(
      context,
      'Đã gửi đề xuất ${draft.questions.length} câu, chờ giảng viên duyệt.',
    );
    Navigator.of(context).pop(true);
  }

  Future<void> _confirmLeave() async {
    final ok = await showConfirmDialog(
      context,
      title: 'Thoát duyệt câu import?',
      message:
          'Các câu đọc từ file và những gì bạn đã duyệt / sửa sẽ bị bỏ, '
          'chưa có gì được gửi lên.',
      confirmLabel: 'Thoát',
      destructive: true,
    );
    if (ok && mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final saving = context.select<SubmissionFormCubit, bool>(
      (c) => c.state.saving,
    );
    final blockers = _blockers;
    return BlocListener<SubmissionFormCubit, SubmissionFormState>(
      listenWhen: (a, b) => a.classes != b.classes,
      listener: (_, _) => _loadTopics(),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !saving) _confirmLeave();
        },
        child: Scaffold(
          backgroundColor: AppColors.backgroundSecondary,
          appBar: AppBar(title: const Text('Duyệt câu import')),
          body: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                QbankBlock(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CourseClassPicker(
                        value: _classId,
                        onChanged: (id) {
                          setState(() => _classId = id);
                          _loadTopics();
                        },
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _title,
                        label: 'Tiêu đề phiên *',
                        hint: 'VD: Ôn tập chương 3 - Cây nhị phân',
                        maxLength: SubmissionLimits.maxTitleLength,
                        onChanged: (_) => setState(() {}),
                      ),
                      if (widget.extraQuestions.isNotEmpty)
                        Text(
                          'Gửi kèm ${widget.extraQuestions.length} câu bạn đã '
                          'soạn ở màn trước.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.textSecondary),
                        ),
                    ],
                  ),
                ),
                const SectionGap(),
                _progress(context),
                const SectionGap(),
                _question(context),
              ],
            ),
          ),
          bottomNavigationBar: _submitBar(context, blockers, saving),
        ),
      ),
    );
  }

  Widget _progress(BuildContext context) {
    final theme = Theme.of(context);
    final done = _items.length - _pending;
    return QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Đã xử lý $done/${_items.length}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (_pending > 0)
                TextButton.icon(
                  onPressed: _jumpToPending,
                  icon: const Icon(Icons.skip_next, size: 18),
                  label: const Text('Tới câu chưa duyệt'),
                ),
            ],
          ),
          Text(
            '$_approved duyệt · ${_count(ImportReviewStatus.skipped)} bỏ · '
            '$_pending chưa duyệt',
            style: theme.textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: _items.isEmpty ? 0 : done / _items.length,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: AppColors.success,
            backgroundColor: AppColors.backgroundTertiary,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var i = 0; i < _items.length; i++) _numberDot(theme, i),
            ],
          ),
        ],
      ),
    );
  }

  Widget _numberDot(ThemeData theme, int i) {
    final (bg, fg) = switch (_items[i].status) {
      ImportReviewStatus.approved => (AppColors.success, AppColors.white),
      ImportReviewStatus.skipped => (
        AppColors.backgroundTertiary,
        AppColors.textTertiary,
      ),
      ImportReviewStatus.pending => (
        AppColors.warningLight,
        AppColors.warningDark,
      ),
    };
    return Semantics(
      button: true,
      label: 'Câu ${i + 1}: ${_items[i].status.label}',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () => _goTo(i),
        child: Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            shape: BoxShape.circle,
            border: i == _current
                ? Border.all(color: AppColors.primary600, width: 2)
                : null,
          ),
          child: ExcludeSemantics(
            child: Text(
              '${i + 1}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
                decoration: _items[i].status == ImportReviewStatus.skipped
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _question(BuildContext context) {
    final i = _current;
    final item = _items[i];
    final (chipColor, chipBg) = switch (item.status) {
      ImportReviewStatus.approved => (
        AppColors.successDark,
        AppColors.successLight,
      ),
      ImportReviewStatus.skipped => (AppColors.textSecondary, AppColors.chip),
      ImportReviewStatus.pending => (
        AppColors.warningDark,
        AppColors.warningLight,
      ),
    };
    final locked = item.status != ImportReviewStatus.pending;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QbankBlock(
          child: Row(
            children: [
              QbankChip(
                label: item.status.label,
                color: chipColor,
                background: chipBg,
              ),
              if (item.edited) ...[
                const SizedBox(width: 6),
                const QbankChip(label: 'Đã sửa'),
              ],
              if (item.editing) ...[
                const SizedBox(width: 6),
                const QbankChip(
                  label: 'Đang sửa',
                  color: AppColors.primary600,
                  background: AppColors.primary50,
                ),
              ],
              const Spacer(),
              IconButton(
                tooltip: 'Câu trước',
                onPressed: i > 0 ? () => _goTo(i - 1) : null,
                icon: const Icon(Icons.chevron_left),
              ),
              Text('${i + 1}/${_items.length}'),
              IconButton(
                tooltip: 'Câu sau',
                onPressed: i < _items.length - 1 ? () => _goTo(i + 1) : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
        ),
        Opacity(
          opacity: item.status == ImportReviewStatus.skipped ? 0.5 : 1,
          child: AbsorbPointer(
            absorbing: locked,
            child: QuestionEditorCard(
              key: ObjectKey(item.editor),
              index: i,
              editor: item.editor,
              issue: item.issue,
              canRemove: false,
              onRemove: () {},
              editContent: item.editing,
              topicField: _topicField(item),
              onChanged: () {
                if (mounted) setState(() {});
              },
              onEdited: () {
                if (item.issue != null) setState(() => item.issue = null);
              },
            ),
          ),
        ),
        QbankBlock(child: _actions(item)),
      ],
    );
  }

  Widget _actions(_Item item) {
    Widget btn(
      String label,
      IconData icon,
      VoidCallback onTap, [
      AppButtonVariant v = AppButtonVariant.outline,
    ]) => Expanded(
      child: AppButton(
        label: label,
        icon: icon,
        variant: v,
        small: true,
        onPressed: onTap,
      ),
    );
    const gap = SizedBox(width: 8);
    return switch (item.status) {
      ImportReviewStatus.pending when item.editing => Column(
        children: [
          Row(
            children: [
              btn('Huỷ sửa', Icons.undo, _cancelEdit, AppButtonVariant.neutral),
              gap,
              btn('Bỏ', Icons.delete_outline, _skip, AppButtonVariant.danger),
            ],
          ),
          const SizedBox(height: 8),
          AppButton(
            label: 'Lưu & duyệt',
            icon: Icons.check,
            small: true,
            onPressed: _approve,
          ),
        ],
      ),
      ImportReviewStatus.pending => Row(
        children: [
          btn('Bỏ', Icons.delete_outline, _skip, AppButtonVariant.danger),
          gap,
          btn('Sửa', Icons.edit_outlined, _startEdit),
          gap,
          btn('Duyệt', Icons.check, _approve, AppButtonVariant.primary),
        ],
      ),
      ImportReviewStatus.approved => Row(
        children: [
          btn('Bỏ', Icons.delete_outline, _skip, AppButtonVariant.danger),
          gap,
          btn('Sửa', Icons.edit_outlined, _startEdit),
          gap,
          btn('Huỷ duyệt', Icons.undo, _undo, AppButtonVariant.neutral),
        ],
      ),
      ImportReviewStatus.skipped => Row(
        children: [btn('Khôi phục', Icons.restore, _undo)],
      ),
    };
  }

  Widget _submitBar(BuildContext context, List<String> blockers, bool saving) {
    final theme = Theme.of(context);
    return Material(
      color: AppColors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final b in blockers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        size: 16,
                        color: AppColors.warningDark,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          b,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.warningDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 4),
              AppButton(
                label: 'Gửi đề xuất',
                loading: saving,
                onPressed: blockers.isEmpty && !saving ? _submit : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
