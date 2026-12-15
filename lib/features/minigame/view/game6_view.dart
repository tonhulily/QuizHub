import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/time_format.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/fb_widgets.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/game_models.dart';
import '../../../data/repositories/game_repository.dart';
import '../../../di/locator.dart';
import '../../question_bank/cubit/load_cubit.dart';
import '../../question_bank/widgets/qbank_widgets.dart';

typedef Game6Data = ({Game6Session? session, GamePrediction? submitted});

class Game6View extends StatelessWidget {
  const Game6View({super.key, this.liveCountdown = true, this.clock});
  final bool liveCountdown;
  final DateTime Function()? clock;

  static Future<Game6Data> load() async {
    final repo = getIt<GameRepository>();
    final session = await repo.game6ActiveSession();
    if (session == null) return (session: null, submitted: null);
    GamePrediction? submitted;
    try {
      final history = await repo.myPredictions(limit: 50);
      submitted = history.items
          .where(
            (p) =>
                p.gameType == GameType.llmIdentification &&
                p.targetId == session.sessionId,
          )
          .firstOrNull;
    } on ApiException {
      submitted = null;
    }
    return (session: session, submitted: submitted);
  }

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => LoadCubit<Game6Data>(load)..load(),
    child: _Game6Page(liveCountdown: liveCountdown, clock: clock),
  );
}

class _Game6Page extends StatelessWidget {
  const _Game6Page({required this.liveCountdown, required this.clock});

  final bool liveCountdown;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LoadCubit<Game6Data>>();
    return Scaffold(
      backgroundColor: AppColors.backgroundSecondary,
      appBar: AppBar(title: const Text('Đoán câu hỏi do AI tạo')),
      body: BlocBuilder<LoadCubit<Game6Data>, LoadState<Game6Data>>(
        builder: (context, state) => switch (state.status) {
          LoadStatus.loading => const LoadingView(),
          LoadStatus.failure => ErrorView(
            error: state.error,
            onRetry: cubit.load,
          ),
          LoadStatus.loaded =>
            state.data!.session == null
                ? RefreshIndicator(
                    onRefresh: () => cubit.load(silent: true),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        EmptyView(
                          icon: AppIcons.quiz,
                          title: 'Chưa có phiên Minigame 6',
                          message:
                              'Phiên mở vào Thứ 7 hàng tuần. Hãy quay lại '
                              'vào Thứ 7 nhé!',
                        ),
                      ],
                    ),
                  )
                : _Game6Body(
                    key: ValueKey(state.data!.session!.sessionId),
                    session: state.data!.session!,
                    submitted: state.data!.submitted,
                    liveCountdown: liveCountdown,
                    clock: clock ?? DateTime.now,
                  ),
        },
      ),
    );
  }
}

class _Game6Body extends StatefulWidget {
  const _Game6Body({
    super.key,
    required this.session,
    required this.submitted,
    required this.liveCountdown,
    required this.clock,
  });

  final Game6Session session;
  final GamePrediction? submitted;
  final bool liveCountdown;
  final DateTime Function() clock;

  @override
  State<_Game6Body> createState() => _Game6BodyState();
}

class _Game6BodyState extends State<_Game6Body> {
  // Vào lại sau khi nộp: hiện đúng các câu đã chọn.
  late final Set<int> _picked = {...?widget.submitted?.selectedLlmQuestionIds};
  late bool _submitted = widget.submitted != null;
  late DateTime _now = widget.clock();
  Timer? _timer;

  Game6Session get _session => widget.session;
  bool get _closed => _session.isClosed(_now);
  bool get _locked => _submitted || _closed;

  @override
  void initState() {
    super.initState();
    if (widget.liveCountdown && _session.endTime != null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _now = widget.clock());
        if (_closed) _timer?.cancel();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_locked) return;
    final total = _session.questions.length;
    final ok = await showConfirmDialog(
      context,
      title: 'Nộp bài?',
      message:
          '${_picked.isEmpty ? 'Bạn chưa chọn câu nào là do AI tạo (coi như '
                    'không có câu nào)' : 'Bạn chọn ${_picked.length}/$total câu là do AI tạo'}. Mỗi phiên chỉ '
          'được nộp 1 lần, nộp rồi không sửa được.',
      confirmLabel: 'Nộp bài',
      cancelLabel: 'Xem lại',
    );
    if (!ok || !mounted) return;
    try {
      await AppFeedback.withLoading(
        () => getIt<GameRepository>().submitGame6(
          sessionId: _session.sessionId,
          llmQuestionIds: _picked.toList()..sort(),
        ),
      );
      if (!mounted) return;
      setState(() => _submitted = true);
      AppFeedback.success(
        context,
        'Đã nộp bài. Kết quả có sau khi phiên kết thúc.',
      );
    } on ApiException catch (e) {
      if (mounted) AppFeedback.error(context, e);
    }
  }

  String _countdown() {
    final end = _session.endTime;
    if (end == null) return '';
    final left = end.difference(_now);
    if (left.isNegative || left == Duration.zero) return 'Đã hết giờ';
    final h = left.inHours;
    final m = left.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = left.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? 'Còn $h:$m:$s' : 'Còn $m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final questions = _session.questions;
    final week = _session.weekNumber;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 16),
            children: [
              const QbankBlock(
                child: ExplanationBox(
                  title: 'Luật chơi',
                  text:
                      'Trong danh sách có cả câu do AI tạo và câu do người '
                      'soạn. Bật công tắc ở những câu bạn nghĩ do AI tạo. '
                      'Trả lời đúng hết và sớm nhất được cộng điểm. Mỗi phiên '
                      'chỉ nộp 1 lần.',
                  icon: AppIcons.info,
                  color: AppColors.infoDark,
                  background: AppColors.infoLight,
                ),
              ),
              const SectionGap(),
              QbankBlock(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            week == null
                                ? 'Phiên Minigame 6'
                                : 'Tuần $week/${_session.year ?? ''}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (_session.startTime != null &&
                              _session.endTime != null)
                            Text(
                              '${TimeFormat.dateTime(_session.startTime!.toLocal())}'
                              ' - ${TimeFormat.dateTime(_session.endTime!.toLocal())}',
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (_session.endTime != null)
                      Text(
                        _countdown(),
                        key: const Key('game6_countdown'),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: _closed
                              ? AppColors.error
                              : AppColors.primary600,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
              for (var i = 0; i < questions.length; i++) ...[
                const SectionGap(),
                _QuestionCard(
                  index: i + 1,
                  question: questions[i],
                  picked: _picked.contains(questions[i].questionId),
                  enabled: !_locked,
                  onChanged: (v) => setState(() {
                    final id = questions[i].questionId;
                    v ? _picked.add(id) : _picked.remove(id);
                  }),
                ),
              ],
            ],
          ),
        ),
        _BottomBar(
          picked: _picked.length,
          total: questions.length,
          submitted: _submitted,
          closed: _closed,
          onSubmit: _submit,
        ),
      ],
    );
  }
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.index,
    required this.question,
    required this.picked,
    required this.enabled,
    required this.onChanged,
  });

  final int index;
  final Game6Question question;
  final bool picked;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Câu $index',
            style: theme.textTheme.labelLarge?.copyWith(
              color: AppColors.primary600,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          QuestionBody(
            content: question.content,
            imageUrls: question.imageUrls,
          ),
          if (question.options.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final o in question.options)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text('${o.key}. ${o.text}'),
              ),
          ],
          const Divider(height: 20),
          SwitchListTile(
            key: Key('game6_switch_${question.questionId}'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: const Text('Tôi nghĩ câu này do AI tạo'),
            value: picked,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.picked,
    required this.total,
    required this.submitted,
    required this.closed,
    required this.onSubmit,
  });

  final int picked;
  final int total;
  final bool submitted;
  final bool closed;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (text, color) = submitted
        ? ('Đã nộp, chờ tổng kết', AppColors.successDark)
        : closed
        ? ('Phiên đã kết thúc, không nộp được nữa', AppColors.error)
        : ('Đã chọn $picked/$total', AppColors.textSecondary);
    return Material(
      color: AppColors.white,
      elevation: 8,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  key: const Key('game6_status'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (!submitted && !closed)
                AppButton(label: 'Nộp bài', expand: false, onPressed: onSubmit),
            ],
          ),
        ),
      ),
    );
  }
}
