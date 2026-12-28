import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/component_tokens.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../data/repositories/question_bank_repository.dart';
import '../../../data/repositories/question_report_store.dart';
import '../../../di/locator.dart';
import '../../profile/cubit/profile_cubit.dart';

/// Giải thích chung về hệ quả của báo lỗi (sinh viên và giảng viên cùng thấy).
const reportRewardNote =
    'Nếu giảng viên xác nhận lỗi, người báo được cộng điểm và tác giả câu hỏi '
    'bị trừ điểm. Điểm thưởng được thông báo gần cuối kỳ.';

/// Hộp nhập mô tả lỗi. Trả về mô tả đã cắt khoảng trắng, null nếu đóng.
/// [alreadySent]: đã báo trước đó, gửi lại là cập nhật.
Future<String?> showReportQuestionSheet(
  BuildContext context, {
  String? initial,
  bool alreadySent = false,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: AppColors.white,
  builder: (_) => _ReportSheet(initial: initial, alreadySent: alreadySent),
);

class _ReportSheet extends StatefulWidget {
  final String? initial;
  final bool alreadySent;
  const _ReportSheet({this.initial, this.alreadySent = false});

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  String get _value => _text.text.trim();

  bool get _valid =>
      _value.isNotEmpty &&
      _value.length <= QuestionBankRepository.maxReportLength;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editing = widget.alreadySent || (widget.initial ?? '').isNotEmpty;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        ComponentTokens.bottomSheetPadding,
        0,
        ComponentTokens.bottomSheetPadding,
        ComponentTokens.bottomSheetPadding +
            MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              editing ? 'Sửa báo lỗi' : 'Báo lỗi câu hỏi',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Đề hoặc đáp án sai? Mô tả rõ chỗ sai để giảng viên thẩm định. '
              '$reportRewardNote',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            if (editing) ...[
              const SizedBox(height: 4),
              Text(
                'Gửi lại sẽ cập nhật báo lỗi trước, không tạo báo lỗi mới.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 12),
            AppTextField(
              controller: _text,
              label: 'Mô tả lỗi (bắt buộc)',
              maxLines: 4,
              maxLength: QuestionBankRepository.maxReportLength,
              autofocus: true,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            AppButton(
              label: editing ? 'Cập nhật báo lỗi' : 'Gửi báo lỗi',
              variant: AppButtonVariant.danger,
              onPressed: _valid ? () => Navigator.pop(context, _value) : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút "Báo lỗi câu hỏi" cho sinh viên ở câu thuộc phiên ĐÃ DUYỆT. Gửi
/// `PUT /questions/{id}/report`; đã báo thì hiện "Đã báo lỗi" và bấm lại để
/// sửa (server cập nhật báo lỗi cũ).
class ReportQuestionButton extends StatefulWidget {
  final int questionId;

  /// Server cho biết đã báo lỗi (`my_interaction.reported`). Mô tả cũ để
  /// điền sẵn chỉ có nếu đã gửi từ máy này.
  final bool reported;

  /// Nội dung đã báo lỗi do server trả về (`report_description`).
  final String? reportDescription;

  const ReportQuestionButton({
    super.key,
    required this.questionId,
    this.reported = false,
    this.reportDescription,
  });

  @override
  State<ReportQuestionButton> createState() => _ReportQuestionButtonState();
}

class _ReportQuestionButtonState extends State<ReportQuestionButton> {
  late final int? _userId = context.read<ProfileCubit>().state.profile?.userId;
  String? _sent;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _readSent();
  }

  @override
  void didUpdateWidget(ReportQuestionButton old) {
    super.didUpdateWidget(old);
    if (old.questionId != widget.questionId) _readSent();
  }

  void _readSent() {
    final id = _userId;
    final local = id == null
        ? null
        : getIt<QuestionReportStore>().get(id, widget.questionId);
    _sent = local ?? widget.reportDescription ?? (widget.reported ? '' : null);
  }

  /// Câu dễ hiểu cho lỗi server theo Swagger của `PUT .../report`.
  static Object _explain(ApiException e) => switch (e.statusCode) {
    403 => 'Chỉ báo lỗi được câu hỏi thuộc phiên đã duyệt.',
    404 => 'Không tìm thấy câu hỏi. Có thể câu đã bị xoá.',
    400 => 'Mô tả lỗi phải từ 1 đến 500 ký tự.',
    _ => e,
  };

  Future<void> _report() async {
    if (_busy) return;
    final text = await showReportQuestionSheet(
      context,
      initial: _sent,
      alreadySent: _sent != null,
    );
    if (text == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppFeedback.withLoading(
        () => getIt<QuestionBankRepository>().report(widget.questionId, text),
      );
      final id = _userId;
      if (id != null) {
        await getIt<QuestionReportStore>().set(id, widget.questionId, text);
      }
      if (!mounted) return;
      final updated = _sent != null;
      setState(() => _sent = text);
      AppFeedback.success(
        context,
        updated
            ? 'Đã cập nhật báo lỗi.'
            : 'Đã gửi báo lỗi. Giảng viên sẽ thẩm định.',
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      final why = _explain(e);
      why is String
          ? AppFeedback.errorMessage(context, why)
          : AppFeedback.error(context, why);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent != null;
    return TextButton.icon(
      onPressed: _busy ? null : _report,
      style: TextButton.styleFrom(
        foregroundColor: sent ? AppColors.textSecondary : AppColors.errorDark,
      ),
      icon: Icon(sent ? AppIcons.success : AppIcons.flag, size: 16),
      label: Text(sent ? 'Đã báo lỗi · Sửa' : 'Báo lỗi câu hỏi'),
    );
  }
}
