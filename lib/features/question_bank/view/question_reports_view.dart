import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/component_tokens.dart';
import '../../../core/design_system/design_tokens.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/time_format.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/question_models.dart';
import '../../../data/repositories/question_bank_repository.dart';
import '../../../di/locator.dart';
import '../cubit/load_cubit.dart';
import '../widgets/qbank_widgets.dart';
import '../widgets/report_question.dart';

/// Giảng viên: danh sách báo lỗi của một câu hỏi (người báo, mô tả, giờ),
/// chọn Xác nhận lỗi hoặc Từ chối kèm ghi chú.
class QuestionReportsView extends StatefulWidget {
  final int questionId;

  const QuestionReportsView({super.key, required this.questionId});

  @override
  State<QuestionReportsView> createState() => _QuestionReportsViewState();
}

class _QuestionReportsViewState extends State<QuestionReportsView> {
  late final _cubit = LoadCubit<ErrorReportDetail>(
    () => getIt<QuestionBankRepository>().errorReports(widget.questionId),
  )..load();

  /// Kết quả vừa thẩm định trên màn này: reportKey -> xác nhận / từ chối.
  final Map<String, bool> _decided = {};
  bool _busy = false;

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  static Object _explain(ApiException e) => switch (e.statusCode) {
    400 => 'Phiếu này không thẩm định được.',
    403 => 'Bạn không có quyền thẩm định câu hỏi này.',
    404 => 'Không tìm thấy báo lỗi hoặc câu hỏi.',
    _ => e,
  };

  Future<void> _decide(ErrorReportTicket r, bool confirmed) async {
    if (_busy) return;
    final notes = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.white,
      builder: (_) => _DecisionSheet(confirmed: confirmed),
    );
    if (notes == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await AppFeedback.withLoading(
        () => getIt<QuestionBankRepository>().reviewErrorReport(
          widget.questionId,
          r.reportKey,
          confirmed: confirmed,
          notes: notes,
        ),
      );
      if (!mounted) return;
      setState(() => _decided[r.reportKey] = confirmed);
      AppFeedback.success(
        context,
        confirmed ? 'Đã xác nhận lỗi.' : 'Đã từ chối báo lỗi.',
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
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.backgroundSecondary,
    appBar: AppBar(title: const Text('Báo lỗi của câu hỏi')),
    body:
        BlocBuilder<LoadCubit<ErrorReportDetail>, LoadState<ErrorReportDetail>>(
          bloc: _cubit,
          builder: (context, state) {
            final detail = state.data;
            final items = detail?.reports;
            if (detail == null || items == null) {
              return state.status == LoadStatus.failure
                  ? ErrorView(error: state.error, onRetry: _cubit.load)
                  : const LoadingView();
            }
            return RefreshIndicator(
              onRefresh: () => _cubit.load(silent: true),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  const _Intro(),
                  const SizedBox(height: ComponentTokens.postGap),
                  _QuestionCard(detail: detail),
                  if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 48),
                      child: EmptyView(
                        icon: AppIcons.flag,
                        title: 'Chưa có báo lỗi',
                        compact: true,
                      ),
                    )
                  else
                    for (final r in items) ...[
                      const SizedBox(height: ComponentTokens.postGap),
                      _ReportTile(
                        item: r,
                        decided: _decided[r.reportKey] ?? r.decision,
                        busy: _busy,
                        onConfirm: () => _decide(r, true),
                        onReject: () => _decide(r, false),
                      ),
                    ],
                ],
              ),
            );
          },
        ),
  );
}

class _QuestionCard extends StatelessWidget {
  final ErrorReportDetail detail;
  const _QuestionCard({required this.detail});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final where = [
      if ((detail.subjectName ?? '').isNotEmpty) detail.subjectName!,
      if ((detail.classCode ?? '').isNotEmpty) 'Lớp ${detail.classCode}',
    ].join(' · ');
    return QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (where.isNotEmpty) ...[
            Text(
              where,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Text(
            detail.content,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          for (final o in detail.options) ...[
            OptionTile(
              option: o,
              look: o.isCorrect == true ? OptionLook.correct : OptionLook.idle,
            ),
            const SizedBox(height: 8),
          ],
          if ((detail.explanation ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            ExplanationBox(title: 'Lời giải', text: detail.explanation!),
          ],
        ],
      ),
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) => QbankBlock(
    child: Text(
      'Sinh viên báo đề hoặc đáp án sai. Kiểm tra từng báo lỗi rồi Xác nhận '
      'lỗi hoặc Từ chối. $reportRewardNote',
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
    ),
  );
}

class _ReportTile extends StatelessWidget {
  final ErrorReportTicket item;

  /// true = đã xác nhận, false = đã từ chối, null = chưa thẩm định.
  final bool? decided;
  final bool busy;
  final VoidCallback onConfirm;
  final VoidCallback onReject;

  const _ReportTile({
    required this.item,
    required this.decided,
    required this.busy,
    required this.onConfirm,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Sinh viên báo lỗi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                TimeFormat.ago(item.createdAt),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            item.description.trim().isEmpty
                ? '(Không có mô tả)'
                : item.description,
            style: theme.textTheme.bodyMedium,
          ),
          if ((item.reviewNote ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Ghi chú: ${item.reviewNote}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (decided != null)
            Align(
              alignment: Alignment.centerLeft,
              child: decided!
                  ? const QbankChip(
                      label: 'Đã xác nhận lỗi',
                      icon: AppIcons.success,
                      color: AppColors.successDark,
                      background: AppColors.successLight,
                    )
                  : const QbankChip(
                      label: 'Đã từ chối',
                      icon: AppIcons.error,
                      color: AppColors.errorDark,
                      background: AppColors.errorLight,
                    ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Từ chối',
                    variant: AppButtonVariant.outline,
                    small: true,
                    onPressed: busy ? null : onReject,
                  ),
                ),
                const SizedBox(width: DesignTokens.spacingSM),
                Expanded(
                  child: AppButton(
                    label: 'Xác nhận lỗi',
                    variant: AppButtonVariant.danger,
                    small: true,
                    onPressed: busy ? null : onConfirm,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Nhập ghi chú cho quyết định. Trả về ghi chú (có thể rỗng), null nếu huỷ.
class _DecisionSheet extends StatefulWidget {
  final bool confirmed;
  const _DecisionSheet({required this.confirmed});

  @override
  State<_DecisionSheet> createState() => _DecisionSheetState();
}

class _DecisionSheetState extends State<_DecisionSheet> {
  final _notes = TextEditingController();

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = widget.confirmed;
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
              c ? 'Xác nhận câu hỏi bị lỗi?' : 'Từ chối báo lỗi?',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              c
                  ? 'Người báo được cộng điểm, tác giả câu hỏi bị trừ điểm.'
                  : 'Câu hỏi được giữ nguyên, không ai bị cộng / trừ điểm.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _notes,
              label: 'Ghi chú (tuỳ chọn)',
              maxLines: 3,
              maxLength: 500,
            ),
            const SizedBox(height: 12),
            AppButton(
              label: c ? 'Xác nhận lỗi' : 'Từ chối',
              variant: c ? AppButtonVariant.danger : AppButtonVariant.primary,
              onPressed: () => Navigator.pop(context, _notes.text.trim()),
            ),
          ],
        ),
      ),
    );
  }
}
