import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/design_tokens.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/fb_widgets.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/question_models.dart';
import '../../../data/models/session_models.dart';
import '../../../data/repositories/media_repository.dart';
import '../../../shared/media/image_picking.dart';
import '../cubit/load_cubit.dart';
import '../cubit/submission_form_cubit.dart';
import '../import/question_txt_parser.dart';
import 'qbank_widgets.dart';

// Ô nhập của một câu hỏi + chọn lớp học phần: dùng chung cho màn tạo / sửa
// phiên đề xuất và màn duyệt câu import.

/// Bộ điều khiển nhập liệu của một câu hỏi.
class QuestionEditor {
  final int? questionId;

  /// URL ảnh minh hoạ đã upload (upload ngay khi chọn ảnh).
  final List<String> mediaUrls;
  final TextEditingController content;
  final TextEditingController explanation;

  /// Chủ đề đã chọn (chỉ ở màn duyệt câu import).
  int? topicId;
  final List<TextEditingController> options;

  /// URL ảnh của từng phương án (null = phương án chỉ có chữ).
  final List<String?> optionMedia;

  /// Đáp án đúng. Câu mới để trống, bắt người dùng tự chọn (chọn sẵn A thì
  /// dễ gửi luôn mà quên kiểm tra).
  int? correct;
  QuestionSource source;
  double confidence;

  /// Vị trí các ô để cuộn tới khi báo lỗi.
  final contentKey = GlobalKey();
  final imagesKey = GlobalKey();
  final optionsKey = GlobalKey();
  final confidenceKey = GlobalKey();

  QuestionEditor({
    this.questionId,
    List<String> mediaUrls = const [],
    String content = '',
    String explanation = '',
    this.topicId,
    List<String> options = const ['', '', '', ''],
    List<String?>? optionMedia,
    this.correct,
    this.source = QuestionSource.human,
    this.confidence = 3,
  }) : mediaUrls = [...mediaUrls],
       content = TextEditingController(text: content),
       explanation = TextEditingController(text: explanation),
       options = [for (final o in options) TextEditingController(text: o)],
       optionMedia =
           optionMedia ?? List.filled(options.length, null, growable: true);

  factory QuestionEditor.from(SubmissionQuestion q) {
    final correct = q.options.indexWhere((o) => o.isCorrect == true);
    return QuestionEditor(
      questionId: q.questionId,
      mediaUrls: q.imageUrls,
      content: q.content,
      explanation: q.explanation ?? '',
      options: [for (final o in q.options) o.text],
      optionMedia: [for (final o in q.options) o.mediaUrl],
      correct: correct < 0 ? null : correct,
      source: q.source,
      confidence: q.confidence ?? 3,
    );
  }

  /// Câu đọc từ file .txt (nguồn mặc định "Tự soạn", người dùng sửa lại được).
  factory QuestionEditor.imported(ParsedQuestion q) => QuestionEditor(
    content: q.content,
    options: q.options,
    correct: q.correctIndex,
  );

  /// Dựng lại từ [QuestionDraft] (VD: huỷ sửa, trả về bản trước khi sửa).
  factory QuestionEditor.fromDraft(QuestionDraft d) {
    final correct = d.options.indexWhere((o) => o.isCorrect == true);
    return QuestionEditor(
      questionId: d.questionId,
      mediaUrls: d.mediaUrls,
      content: d.content,
      explanation: d.explanation ?? '',
      topicId: d.topicId,
      options: [for (final o in d.options) o.text],
      optionMedia: [for (final o in d.options) o.mediaUrl],
      correct: correct < 0 ? null : correct,
      source: d.source,
      confidence: d.confidence ?? 3,
    );
  }

  /// Câu chưa nhập gì (thay bằng câu import thay vì để lại câu trống).
  bool get isBlank =>
      content.text.trim().isEmpty &&
      explanation.text.trim().isEmpty &&
      mediaUrls.isEmpty &&
      options.every((o) => o.text.trim().isEmpty) &&
      optionMedia.every((m) => m == null);

  static String keyOf(int i) => String.fromCharCode(65 + i); // A, B, C...

  void addOption() {
    options.add(TextEditingController());
    optionMedia.add(null);
  }

  void removeOption(int i) {
    options.removeAt(i).dispose();
    optionMedia.removeAt(i);
    final c = correct;
    if (c == i) {
      correct = null;
    } else if (c != null && c > i) {
      correct = c - 1;
    }
  }

  GlobalKey anchorOf(DraftField f) => switch (f) {
    DraftField.images => imagesKey,
    DraftField.options || DraftField.correct => optionsKey,
    DraftField.confidence => confidenceKey,
    _ => contentKey,
  };

  QuestionDraft toDraft() => QuestionDraft(
    questionId: questionId,
    content: content.text,
    mediaUrls: mediaUrls,
    explanation: explanation.text,
    topicId: topicId,
    source: source,
    confidence: confidence,
    options: [
      for (var i = 0; i < options.length; i++)
        QuestionOption(
          key: keyOf(i),
          text: options[i].text,
          isCorrect: i == correct,
          mediaUrl: optionMedia[i],
        ),
    ],
  );

  void dispose() {
    content.dispose();
    explanation.dispose();
    for (final c in options) {
      c.dispose();
    }
  }
}

/// Chọn môn: chỉ các môn đang học (đề xuất môn khác bị 403).
class CourseClassPicker extends StatelessWidget {
  final int? value;
  final String? errorText;
  final ValueChanged<int?> onChanged;

  const CourseClassPicker({
    super.key,
    required this.value,
    this.errorText,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final state = context.watch<SubmissionFormCubit>().state;
    if (state.classesStatus == LoadStatus.loading) {
      return const SizedBox(height: 56, child: LoadingView());
    }
    if (state.classesStatus == LoadStatus.failure) {
      return ErrorView(
        error: state.error,
        compact: true,
        onRetry: context.read<SubmissionFormCubit>().loadClasses,
      );
    }
    if (state.classes.isEmpty) {
      return const ExplanationBox(
        title: 'Bạn chưa tham gia lớp học phần nào trong học kỳ này',
        text: 'Chỉ đề xuất được câu hỏi cho lớp học phần của học kỳ hiện tại.',
        icon: AppIcons.errorOutline,
        color: AppColors.warningDark,
        background: AppColors.warningLight,
      );
    }
    final valid = state.classes.any((c) => c.courseClassId == value);
    return DropdownButtonFormField<int>(
      initialValue: valid ? value : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Lớp học phần *',
        prefixIcon: const Icon(AppIcons.subject),
        errorText: errorText,
      ),
      items: [
        for (final c in state.classes)
          DropdownMenuItem(
            value: c.courseClassId,
            child: Text(c.label, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: onChanged,
    );
  }
}

class QuestionEditorCard extends StatelessWidget {
  final int index;
  final QuestionEditor editor;

  /// Lỗi nhập liệu của câu này (null nếu không có).
  final DraftIssue? issue;
  final bool canRemove;
  final VoidCallback onRemove;

  /// Đổi cấu trúc câu (đáp án, ảnh, thêm / bớt phương án): dựng lại form.
  final VoidCallback onChanged;

  /// Gõ chữ trong các ô của câu (không cần dựng lại form).
  final VoidCallback onEdited;

  /// false: nội dung và phương án chỉ hiển thị (duyệt câu import mà không
  /// sửa); vẫn đặt được ảnh, lời giải, nguồn, độ tự tin, chủ đề.
  final bool editContent;

  /// Ô chọn chủ đề (chỉ màn duyệt câu import), null thì ẩn.
  final Widget? topicField;

  const QuestionEditorCard({
    super.key,
    required this.index,
    required this.editor,
    this.issue,
    required this.canRemove,
    required this.onRemove,
    required this.onChanged,
    required this.onEdited,
    this.editContent = true,
    this.topicField,
  });

  String? _errorOf(DraftField f, {int? option}) {
    final i = issue;
    return i != null && i.field == f && i.option == option ? i.message : null;
  }

  Future<void> _addQuestionImage(BuildContext context) async {
    final r = await pickAndUploadImage(context, purpose: MediaPurpose.question);
    if (r == null || !context.mounted) return;
    editor.mediaUrls.add(r.url);
    onChanged();
  }

  Future<void> _setOptionImage(BuildContext context, int i) async {
    final r = await pickAndUploadImage(context, purpose: MediaPurpose.question);
    // Phương án có thể đã bị xoá trong lúc đang upload
    if (r == null || !context.mounted || i >= editor.optionMedia.length) {
      return;
    }
    editor.optionMedia[i] = r.url;
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = editor;
    final level = RatingLevel.fromValue(e.confidence)!;
    // Lỗi của cả nhóm phương án (thiếu / thừa phương án, chưa chọn đáp án đúng)
    final optionsError =
        _errorOf(DraftField.options) ?? _errorOf(DraftField.correct);
    final needCorrect = _errorOf(DraftField.correct) != null;
    return QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Câu ${index + 1}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.primary600,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (canRemove)
                IconButton(
                  tooltip: 'Xoá câu ${index + 1}',
                  icon: const Icon(AppIcons.delete, color: AppColors.error),
                  onPressed: onRemove,
                ),
            ],
          ),
          if (editContent)
            AppTextField(
              key: e.contentKey,
              controller: e.content,
              label: 'Nội dung câu hỏi *',
              maxLines: 4,
              errorText: _errorOf(DraftField.content),
              onChanged: (_) => onEdited(),
            )
          else
            Text(
              e.content.text,
              key: e.contentKey,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          const SizedBox(height: 8),
          _ImageStrip(
            key: e.imagesKey,
            urls: e.mediaUrls,
            onAdd: e.mediaUrls.length < SubmissionLimits.maxImagesPerQuestion
                ? () => _addQuestionImage(context)
                : null,
            onRemove: (i) {
              e.mediaUrls.removeAt(i);
              onChanged();
            },
          ),
          if (_errorOf(DraftField.images) case final m?) ...[
            const SizedBox(height: 6),
            DraftErrorLine(m),
          ],
          const SizedBox(height: 16),
          Container(
            key: e.optionsKey,
            padding: optionsError == null
                ? EdgeInsets.zero
                : const EdgeInsets.fromLTRB(4, 8, 4, 0),
            decoration: optionsError == null
                ? null
                : BoxDecoration(
                    border: Border.all(color: AppColors.error),
                    borderRadius: BorderRadius.circular(DesignTokens.radiusSM),
                  ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: editContent
                  ? _options(context, theme, optionsError, needCorrect)
                  : _readOnlyOptions(theme, optionsError),
            ),
          ),
          const SizedBox(height: 8),
          AppTextField(
            controller: e.explanation,
            label: 'Lời giải (tuỳ chọn)',
            maxLines: 3,
          ),
          if (topicField case final field?) ...[
            const SizedBox(height: 12),
            field,
          ],
          const SizedBox(height: 16),
          Text(
            'Nguồn câu hỏi',
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          SegmentedButton<QuestionSource>(
            showSelectedIcon: false,
            segments: [
              for (final s in QuestionSource.values)
                ButtonSegment(value: s, label: Text(s.label)),
            ],
            selected: {e.source},
            onSelectionChanged: (v) {
              e.source = v.first;
              onChanged();
            },
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                AppIcons.lock,
                size: 14,
                color: AppColors.textTertiary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Giảng viên không thấy nguồn này (để duyệt và chấm khách '
                  'quan). Hãy chọn đúng: câu do AI sinh thì chọn "AI sinh".',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Độ tự tin: ${level.value} - ${level.confidenceLabel}',
            key: e.confidenceKey,
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          Slider(
            value: e.confidence,
            min: 0,
            max: 4,
            divisions: 4,
            label: level.confidenceLabel,
            activeColor: AppColors.primary600,
            onChanged: (v) {
              e.confidence = v;
              onChanged();
            },
          ),
          if (_errorOf(DraftField.confidence) case final m?) ...[
            DraftErrorLine(m),
            const SizedBox(height: 6),
          ],
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.backgroundTertiary,
              borderRadius: BorderRadius.circular(DesignTokens.radiusSM),
            ),
            child: Text(
              'Độ tự tin cho biết bạn chắc chắn câu hỏi đúng tới mức nào '
              '(0: có thể sai, 4: rất chắc chắn).',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Phương án chỉ hiển thị, đánh dấu đáp án đúng.
  List<Widget> _readOnlyOptions(ThemeData theme, String? groupError) {
    final e = editor;
    return [
      Text(
        'Phương án',
        style: theme.textTheme.labelLarge?.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
      if (groupError != null) ...[
        const SizedBox(height: 4),
        DraftErrorLine(groupError),
      ],
      const SizedBox(height: 8),
      for (var i = 0; i < e.options.length; i++)
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: e.correct == i
                ? AppColors.successLight
                : AppColors.backgroundTertiary,
            borderRadius: BorderRadius.circular(DesignTokens.radiusSM),
            border: _errorOf(DraftField.options, option: i) == null
                ? null
                : Border.all(color: AppColors.error),
          ),
          child: Row(
            children: [
              Text(
                '${QuestionEditor.keyOf(i)}.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(e.options[i].text)),
              if (e.correct == i)
                const Icon(
                  AppIcons.success,
                  color: AppColors.success,
                  semanticLabel: 'Đáp án đúng',
                ),
            ],
          ),
        ),
    ];
  }

  /// Nhóm phương án: chọn đáp án đúng, nội dung, ảnh, thêm / bớt.
  List<Widget> _options(
    BuildContext context,
    ThemeData theme,
    String? groupError,
    bool needCorrect,
  ) {
    final e = editor;
    return [
      Text(
        'Phương án (chạm vòng tròn để chọn đáp án đúng)',
        style: theme.textTheme.labelLarge?.copyWith(
          color: AppColors.textSecondary,
        ),
      ),
      if (groupError != null) ...[
        const SizedBox(height: 4),
        DraftErrorLine(groupError),
      ],
      const SizedBox(height: 8),
      for (var i = 0; i < e.options.length; i++)
        Padding(
          key: ObjectKey(e.options[i]),
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Chọn ${QuestionEditor.keyOf(i)} là đáp án đúng',
                    onPressed: () {
                      e.correct = i;
                      onChanged();
                    },
                    icon: Icon(
                      e.correct == i ? AppIcons.success : AppIcons.radioOff,
                      color: e.correct == i
                          ? AppColors.success
                          : needCorrect
                          ? AppColors.error
                          : AppColors.textTertiary,
                    ),
                  ),
                  Expanded(
                    child: AppTextField(
                      controller: e.options[i],
                      label: 'Phương án ${QuestionEditor.keyOf(i)}',
                      errorText: _errorOf(DraftField.options, option: i),
                      onChanged: (_) => onEdited(),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Ảnh cho phương án ${QuestionEditor.keyOf(i)}',
                    icon: Icon(
                      e.optionMedia[i] == null
                          ? AppIcons.photos
                          : AppIcons.photosFill,
                      color: e.optionMedia[i] == null
                          ? AppColors.textTertiary
                          : AppColors.primary600,
                    ),
                    onPressed: () => _setOptionImage(context, i),
                  ),
                  if (e.options.length > SubmissionLimits.minOptions)
                    IconButton(
                      tooltip: 'Bỏ phương án ${QuestionEditor.keyOf(i)}',
                      icon: const Icon(AppIcons.close, size: 18),
                      onPressed: () {
                        e.removeOption(i);
                        onChanged();
                      },
                    ),
                ],
              ),
              if (e.optionMedia[i] case final url?)
                Padding(
                  padding: const EdgeInsets.only(left: 48, top: 6),
                  child: _Thumb(
                    url: url,
                    onRemove: () {
                      e.optionMedia[i] = null;
                      onChanged();
                    },
                  ),
                ),
            ],
          ),
        ),
      if (e.options.length < SubmissionLimits.maxOptions)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              e.addOption();
              onChanged();
            },
            icon: const Icon(AppIcons.add, size: 18),
            label: const Text('Thêm phương án'),
          ),
        ),
    ];
  }
}

/// Dòng báo lỗi đỏ ngay dưới ô nhập (cùng kiểu chữ lỗi của TextField).
class DraftErrorLine extends StatelessWidget {
  final String message;
  const DraftErrorLine(this.message, {super.key});

  @override
  Widget build(BuildContext context) => Text(
    message,
    style: Theme.of(
      context,
    ).textTheme.bodySmall?.copyWith(color: AppColors.error),
  );
}

/// Hàng ảnh minh hoạ của câu hỏi + ô "Thêm ảnh".
class _ImageStrip extends StatelessWidget {
  final List<String> urls;

  /// null khi đã đủ số ảnh tối đa.
  final VoidCallback? onAdd;
  final ValueChanged<int> onRemove;

  const _ImageStrip({
    super.key,
    required this.urls,
    this.onAdd,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < urls.length; i++)
          _Thumb(url: urls[i], onRemove: () => onRemove(i)),
        if (onAdd != null)
          Material(
            color: AppColors.backgroundSecondary,
            borderRadius: BorderRadius.circular(DesignTokens.radiusSM),
            child: InkWell(
              borderRadius: BorderRadius.circular(DesignTokens.radiusSM),
              onTap: onAdd,
              // Tối thiểu bằng ô ảnh, tự giãn khi máy đặt cỡ chữ lớn
              child: Container(
                constraints: const BoxConstraints(
                  minWidth: _Thumb.size,
                  minHeight: _Thumb.size,
                ),
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(AppIcons.photos, color: AppColors.textSecondary),
                    const SizedBox(height: 4),
                    Text(
                      urls.isEmpty
                          ? 'Thêm ảnh'
                          : '${urls.length}/${SubmissionLimits.maxImagesPerQuestion}',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Ảnh vuông nhỏ (cắt giữa) có nút gỡ ở góc.
class _Thumb extends StatelessWidget {
  static const double size = 76;

  final String url;
  final VoidCallback onRemove;

  const _Thumb({required this.url, required this.onRemove});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(DesignTokens.radiusSM),
          child: CachedNetworkImage(
            imageUrl: url,
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => const ColoredBox(
              color: AppColors.chip,
              child: Icon(AppIcons.imageBroken, color: AppColors.textTertiary),
            ),
          ),
        ),
        Positioned(
          top: 2,
          right: 2,
          child: CircleIconButton(
            icon: AppIcons.close,
            size: 24,
            iconSize: 14,
            background: AppColors.overlay,
            color: AppColors.white,
            tooltip: 'Gỡ ảnh',
            onTap: onRemove,
          ),
        ),
      ],
    ),
  );
}
