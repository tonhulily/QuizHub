import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/component_tokens.dart';
import '../../../core/design_system/design_tokens.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/fb_widgets.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/question_models.dart';
import '../../../data/models/review_models.dart';
import '../../../data/models/session_models.dart';
import '../../../data/repositories/review_repository.dart';
import '../../../di/locator.dart';
import '../cubit/ai_refine_cubit.dart';
import '../cubit/load_cubit.dart';
import '../widgets/qbank_widgets.dart';

class ReviewSessionView extends StatefulWidget {
  final ReviewSession session;

  const ReviewSessionView({super.key, required this.session});

  @override
  State<ReviewSessionView> createState() => _ReviewSessionViewState();
}

class _ReviewSessionViewState extends State<ReviewSessionView> {
  late final LoadCubit<ReviewDetail> _cubit = LoadCubit<ReviewDetail>(
    () => getIt<ReviewRepository>().detail(widget.session.sessionId),
  )..load();

  bool _busy = false;

  @override
  void dispose() {
    _cubit.close();
    super.dispose();
  }

  Future<bool> _run(Future<void> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      await AppFeedback.withLoading(action);
      await _cubit.load(silent: true);
      return true;
    } on ApiException catch (e) {
      if (mounted) AppFeedback.error(context, e);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve(List<int> ids) async {
    if (ids.isEmpty) return;
    await _run(() => getIt<ReviewRepository>().approve(ids));
  }

  Future<void> _reject(ReviewQuestion q) async {
    final result = await showModalBottomSheet<_RejectChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _RejectSheet(),
    );
    if (result == null || !mounted) return;
    await _run(
      () => getIt<ReviewRepository>().reject(
        [q.questionId],
        code: result.code,
        reason: result.reason,
      ),
    );
  }

  /// Giảng viên nhờ AI chỉnh câu trong phiên mình duyệt. Áp dụng bản AI thì
  /// tải lại để thấy nội dung mới.
  Future<void> _aiRefine(ReviewQuestion q, int index) async {
    final changed = await Navigator.of(context).pushNamed(
      AppRoutes.qbankAiRefine,
      arguments: AiRefineArgs(AiTarget.fromReview(q, index)),
    );
    if (changed == true && mounted) await _cubit.load(silent: true);
  }

  Future<void> _complete(ReviewDetail d) async {
    final pending = d.count(QuestionStatus.pending);
    final ok = await showConfirmDialog(
      context,
      title: 'Chốt duyệt phiên?',
      message: pending > 0
          ? 'Còn $pending câu chưa xử lý sẽ bị từ chối. '
                'Sau khi chốt không đổi lại được.'
          : 'Sau khi chốt không đổi lại được kết quả.',
      confirmLabel: 'Chốt duyệt',
      destructive: pending > 0,
    );
    if (!ok || !mounted) return;
    final done = await _run(
      () => getIt<ReviewRepository>().complete(widget.session.sessionId),
    );
    if (done && mounted) {
      AppFeedback.success(context, 'Đã chốt duyệt phiên.');
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.backgroundSecondary,
    appBar: AppBar(title: Text(widget.session.title, maxLines: 1)),
    body: BlocBuilder<LoadCubit<ReviewDetail>, LoadState<ReviewDetail>>(
      bloc: _cubit,
      builder: (context, state) {
        final data = state.data;
        if (data == null) {
          return state.status == LoadStatus.failure
              ? ErrorView(error: state.error, onRetry: _cubit.load)
              : const LoadingView();
        }
        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 16),
                children: [
                  _Summary(session: widget.session, detail: data),
                  for (var i = 0; i < data.questions.length; i++) ...[
                    const SizedBox(height: ComponentTokens.postGap),
                    _ReviewQuestionCard(
                      index: i + 1,
                      question: data.questions[i],
                      readOnly: data.readOnly,
                      busy: _busy,
                      onApprove: () => _approve([data.questions[i].questionId]),
                      onReject: () => _reject(data.questions[i]),
                      onAiRefine: () => _aiRefine(data.questions[i], i),
                    ),
                  ],
                ],
              ),
            ),
            if (!data.readOnly)
              _BottomBar(
                detail: data,
                busy: _busy,
                onApproveAll: () => _approve(data.pendingIds),
                onComplete: () => _complete(data),
              ),
          ],
        );
      },
    ),
  );
}

class _Summary extends StatelessWidget {
  final ReviewSession session;
  final ReviewDetail detail;

  const _Summary({required this.session, required this.detail});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = session;
    final info = [
      if (s.classCode != null) 'Lớp ${s.classCode}',
      if (s.semesterName != null) s.semesterName!,
      if (s.authorName != null) 'Người đề xuất: ${s.authorName}',
    ].join(' · ');
    return QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              SessionStatusChip(
                status: detail.status == SessionStatus.unknown
                    ? s.status
                    : detail.status,
              ),
              QbankChip(
                label: '${detail.count(QuestionStatus.approved)} đã duyệt',
                color: AppColors.successDark,
                background: AppColors.successLight,
              ),
              QbankChip(
                label: '${detail.count(QuestionStatus.rejected)} từ chối',
                color: AppColors.errorDark,
                background: AppColors.errorLight,
              ),
              QbankChip(
                label: '${detail.count(QuestionStatus.pending)} chờ duyệt',
                color: AppColors.warningDark,
                background: AppColors.warningLight,
              ),
            ],
          ),
          if (info.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              info,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ],
          if ((s.content ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(s.content!, style: theme.textTheme.bodyMedium),
          ],
          if (detail.readOnly) ...[
            const SizedBox(height: 8),
            Text(
              'Phiên đã chốt, chỉ xem.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textTertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReviewQuestionCard extends StatelessWidget {
  final int index;
  final ReviewQuestion question;
  final bool readOnly;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onAiRefine;

  const _ReviewQuestionCard({
    required this.index,
    required this.question,
    required this.readOnly,
    required this.busy,
    required this.onApprove,
    required this.onReject,
    required this.onAiRefine,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = question;
    return QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Câu $index',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.primary600,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              QuestionStatusChip(status: q.status),
              const Spacer(),
              if (q.difficulty != Difficulty.unclassified)
                Text(
                  q.difficulty.label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          QuestionBody(content: q.content, imageUrls: q.imageUrls),
          const SizedBox(height: 12),
          for (final o in q.options) ...[
            OptionTile(
              option: o,
              look: o.isCorrect == true ? OptionLook.correct : OptionLook.idle,
            ),
            const SizedBox(height: 8),
          ],
          if ((q.explanation ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            ExplanationBox(title: 'Lời giải', text: q.explanation!),
          ],
          for (final w in q.duplicates) ...[
            const SizedBox(height: 8),
            ExplanationBox(
              title: _duplicateTitle(w),
              text: w.snippet ?? '',
              color: AppColors.warningDark,
              background: AppColors.warningLight,
              icon: AppIcons.info,
            ),
          ],
          if (q.status == QuestionStatus.rejected &&
              (q.rejectionCode != null ||
                  (q.rejectionReason ?? '').isNotEmpty)) ...[
            const SizedBox(height: 8),
            ExplanationBox(
              title: q.rejectionCode?.label ?? 'Bị từ chối',
              text: q.rejectionReason ?? '',
              color: AppColors.errorDark,
              background: AppColors.errorLight,
            ),
          ],
          if (!readOnly) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: busy ? null : onAiRefine,
                icon: const Icon(AppIcons.bolt, size: 16),
                label: const Text('AI gợi ý'),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'Từ chối',
                    variant: AppButtonVariant.outline,
                    small: true,
                    onPressed: busy || q.status == QuestionStatus.rejected
                        ? null
                        : onReject,
                  ),
                ),
                const SizedBox(width: DesignTokens.spacingSM),
                Expanded(
                  child: AppButton(
                    label: 'Duyệt',
                    small: true,
                    onPressed: busy || q.status == QuestionStatus.approved
                        ? null
                        : onApprove,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  static String _duplicateTitle(DuplicateWarning w) {
    final pct = w.similarity == null
        ? ''
        : ' (${(w.similarity! * 100).round()}%)';
    final where = w.sameSession ? 'cùng phiên' : 'ngân hàng câu hỏi';
    return 'Giống câu #${w.similarQuestionId} - $where$pct';
  }
}

class _BottomBar extends StatelessWidget {
  final ReviewDetail detail;
  final bool busy;
  final VoidCallback onApproveAll;
  final VoidCallback onComplete;

  const _BottomBar({
    required this.detail,
    required this.busy,
    required this.onApproveAll,
    required this.onComplete,
  });

  @override
  Widget build(BuildContext context) {
    final pending = detail.pendingIds.length;
    return FlatSection(
      padding: EdgeInsets.fromLTRB(
        DesignTokens.spacingMD,
        8,
        DesignTokens.spacingMD,
        8 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Row(
        children: [
          Expanded(
            child: AppButton(
              label: pending > 0 ? 'Duyệt $pending câu còn lại' : 'Duyệt hết',
              variant: AppButtonVariant.outline,
              small: true,
              onPressed: busy || pending == 0 ? null : onApproveAll,
            ),
          ),
          const SizedBox(width: DesignTokens.spacingSM),
          Expanded(
            child: AppButton(
              label: 'Chốt duyệt',
              small: true,
              onPressed: busy ? null : onComplete,
            ),
          ),
        ],
      ),
    );
  }
}

class _RejectChoice {
  final RejectionCode code;
  final String? reason;
  const _RejectChoice(this.code, this.reason);
}

class _RejectSheet extends StatefulWidget {
  const _RejectSheet();

  @override
  State<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends State<_RejectSheet> {
  RejectionCode _code = RejectionCode.lowQuality;
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              'Lý do từ chối',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            RadioGroup<RejectionCode>(
              groupValue: _code,
              onChanged: (v) => setState(() => _code = v ?? _code),
              child: Column(
                children: [
                  for (final c in RejectionCode.choices)
                    RadioListTile<RejectionCode>(
                      value: c,
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(c.label),
                    ),
                ],
              ),
            ),
            TextField(
              controller: _reason,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                hintText: 'Ghi chú cho người đề xuất (không bắt buộc)',
              ),
            ),
            const SizedBox(height: 8),
            AppButton(
              label: 'Từ chối câu hỏi',
              variant: AppButtonVariant.danger,
              onPressed: () =>
                  Navigator.pop(context, _RejectChoice(_code, _reason.text)),
            ),
          ],
        ),
      ),
    );
  }
}
