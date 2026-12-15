import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/component_tokens.dart';
import '../../../core/widgets/fb_widgets.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/game_models.dart';
import '../../../data/models/question_models.dart';
import '../../question_bank/widgets/qbank_widgets.dart';
import '../widgets/game_widgets.dart';

/// Chi tiết một lượt Minigame 3: kết quả chung và từng câu (mã câu, thứ tự,
/// độ tự tin đã khai, điểm trung bình, số lượt đánh giá, nhận định).
/// Dữ liệu lấy sẵn từ `GET /games/my-predictions`, không gọi thêm API.
class Game3ResultView extends StatelessWidget {
  final GamePrediction prediction;
  const Game3ResultView({super.key, required this.prediction});

  @override
  Widget build(BuildContext context) {
    final g = prediction.game3 ?? const Game3Result();
    return Scaffold(
      backgroundColor: AppColors.backgroundSecondary,
      appBar: AppBar(title: const Text('Kết quả Minigame 3')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          PredictionTile(prediction: prediction),
          const SectionGap(),
          if (g.questions.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 32),
              child: EmptyView(
                icon: AppIcons.bolt,
                title: 'Chưa có chi tiết từng câu',
                message: 'Kết quả từng câu sẽ hiện ở đây sau khi tổng kết.',
              ),
            )
          else
            for (final (i, q) in g.questions.indexed) ...[
              if (i > 0) const SizedBox(height: ComponentTokens.postGap),
              _QuestionRow(index: i, q: q),
            ],
        ],
      ),
    );
  }
}

class _QuestionRow extends StatelessWidget {
  final int index;
  final Game3QuestionResult q;
  const _QuestionRow({required this.index, required this.q});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: AppColors.textSecondary,
    );
    String level(double v) {
      final l = RatingLevel.fromValue(v);
      return l == null ? formatPoints(v) : '${formatPoints(v)} - ${l.label}';
    }

    final rows = <(String, String)>[
      if (q.questionCode != null) ('Mã câu', q.questionCode!),
      if (q.order != null) ('Thứ tự', 'Câu ${q.order}'),
      if (q.confidence != null) ('Độ tự tin đã khai', level(q.confidence!)),
      if (q.averageRating != null)
        ('Điểm trung bình', formatPoints(q.averageRating!)),
      if (q.ratingCount != null) ('Số lượt đánh giá', '${q.ratingCount}'),
      if (q.verdict != null) ('Nhận định', q.verdict!),
    ];
    final (chipColor, chipBg) = switch (q.matched) {
      true => (AppColors.successDark, AppColors.successLight),
      false => (AppColors.errorDark, AppColors.errorLight),
      null => (AppColors.textSecondary, AppColors.chip),
    };
    return QbankBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Câu ${q.order ?? index + 1}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (q.matched != null)
                QbankChip(
                  label: q.matched! ? 'Khớp' : 'Không khớp',
                  color: chipColor,
                  background: chipBg,
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 150, child: Text(label, style: muted)),
                  Expanded(child: Text(value)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
