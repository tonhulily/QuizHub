import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/app_icons.dart';
import '../../../core/design_system/component_tokens.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../data/models/question_models.dart';

/// Đánh giá người dùng chọn trong [showRatingSheet].
class RatingInput {
  final int rating;
  final String? comment;

  const RatingInput({required this.rating, this.comment});
}

/// Bottom sheet chấm câu hỏi theo thang 0-4 của backend. Báo đề / đáp án
/// sai là luồng riêng (`showReportQuestionSheet`), không nằm ở đây.
/// Trả về null nếu người dùng đóng sheet.
Future<RatingInput?> showRatingSheet(BuildContext context) =>
    showModalBottomSheet<RatingInput>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.white,
      builder: (_) => const _RatingSheet(),
    );

class _RatingSheet extends StatefulWidget {
  const _RatingSheet();

  @override
  State<_RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends State<_RatingSheet> {
  final _comment = TextEditingController();
  RatingLevel? _level;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  bool get _canSubmit => _level != null;

  void _submit() {
    if (!_canSubmit) return;
    final note = _comment.text.trim();
    Navigator.pop(
      context,
      RatingInput(rating: _level!.value, comment: note.isEmpty ? null : note),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
              'Đánh giá câu hỏi',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Mỗi câu chỉ đánh giá được một lần.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            // Mức cao lên trước: người dùng hay chọn "hay" / "cơ bản" nhất
            for (final level in RatingLevel.values.reversed)
              _LevelRow(
                level: level,
                selected: _level == level,
                enabled: true,
                onTap: () => setState(() => _level = level),
              ),
            const SizedBox(height: 4),
            Text(
              'Đề hoặc đáp án sai? Dùng nút "Báo lỗi câu hỏi" để giảng viên '
              'thẩm định.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            AppTextField(
              controller: _comment,
              label: 'Nhận xét (tuỳ chọn)',
              maxLines: 3,
              maxLength: 500,
            ),
            const SizedBox(height: 12),
            AppButton(
              label: 'Gửi đánh giá',
              onPressed: _canSubmit ? _submit : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _LevelRow extends StatelessWidget {
  final RatingLevel level;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  const _LevelRow({
    required this.level,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = enabled ? AppColors.textPrimary : AppColors.textDisabled;
    return InkWell(
      onTap: enabled ? onTap : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Icon(
              selected ? AppIcons.radioOn : AppIcons.radioOff,
              color: selected ? AppColors.primary600 : AppColors.textTertiary,
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 22,
              child: Text(
                '${level.value}',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    level.label,
                    style: theme.textTheme.bodyLarge?.copyWith(color: color),
                  ),
                  Text(
                    level.hint,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
