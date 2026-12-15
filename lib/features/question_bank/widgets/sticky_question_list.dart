import 'package:flutter/material.dart';

import '../../../core/design_system/app_colors.dart';
import '../../../core/design_system/component_tokens.dart';
import '../../../core/design_system/design_tokens.dart';
import '../../../core/widgets/fb_widgets.dart';
import '../../../data/models/media_item.dart';
import '../../../shared/post/post_media_grid.dart';

/// Một câu trong [StickyQuestionList]: phần đầu ("Câu N" + nội dung) dính ở
/// đầu vùng cuộn khi cuộn qua đáp án / lời giải của câu.
class StickyQuestion {
  final Key? key;

  /// Vd "Câu 3".
  final String label;
  final String content;

  /// Nhãn nhỏ cạnh [label] (trạng thái, độ khó...).
  final List<Widget> badges;

  /// Nút ở cuối dòng tiêu đề (vd "AI gợi ý").
  final Widget? action;

  /// Ảnh của câu hỏi: nằm ở thân, không dính (tránh che quá nhiều màn hình).
  final List<String> imageUrls;

  /// Phần còn lại của câu (phương án, lời giải, nút...), nền trắng.
  final List<Widget> body;

  /// Các khối riêng bên dưới thân nhưng vẫn thuộc câu này (đầu câu vẫn dính).
  final List<Widget> below;

  const StickyQuestion({
    this.key,
    required this.label,
    required this.content,
    this.badges = const [],
    this.action,
    this.imageUrls = const [],
    this.body = const [],
    this.below = const [],
  });
}

/// Danh sách nhiều câu hỏi có đầu câu dính: cuộn qua đáp án của câu N thì
/// "Câu N + nội dung" đứng yên ở trên; câu N+1 tới thì đẩy câu N đi và thế
/// chỗ (cuộn ngược tương tự). Chỉ đổi cách hiển thị, mọi nút / trạng thái
/// nằm trong [StickyQuestion.body] giữ nguyên.
class StickyQuestionList extends StatelessWidget {
  /// Khối không dính ở đầu danh sách (thông tin phiên, đề...).
  final List<Widget> header;
  final List<StickyQuestion> questions;

  /// Khối ở cuối danh sách (vd trạng thái rỗng).
  final List<Widget> footer;
  final double bottomPadding;

  /// Khoảng xám giữa các câu (và giữa [header] với câu đầu).
  final bool gapBetween;
  final ScrollPhysics? physics;

  const StickyQuestionList({
    super.key,
    this.header = const [],
    required this.questions,
    this.footer = const [],
    this.bottomPadding = 24,
    this.gapBetween = true,
    this.physics,
  });

  @override
  Widget build(BuildContext context) => CustomScrollView(
    physics: physics ?? const AlwaysScrollableScrollPhysics(),
    slivers: [
      for (final w in header) SliverToBoxAdapter(child: w),
      for (var i = 0; i < questions.length; i++) ...[
        if (gapBetween && (i > 0 || header.isNotEmpty))
          const SliverToBoxAdapter(child: SectionGap()),
        _section(questions[i]),
      ],
      for (final w in footer) SliverToBoxAdapter(child: w),
      SliverToBoxAdapter(child: SizedBox(height: bottomPadding)),
    ],
  );

  Widget _section(StickyQuestion q) => SliverMainAxisGroup(
    key: q.key,
    slivers: [
      PinnedHeaderSliver(child: StickyQuestionHeader(question: q)),
      SliverToBoxAdapter(
        child: FlatSection(
          padding: const EdgeInsets.fromLTRB(
            DesignTokens.spacingMD,
            0,
            DesignTokens.spacingMD,
            DesignTokens.spacingMD,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (q.imageUrls.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  PostMediaGrid(
                    media: [for (final u in q.imageUrls) MediaItem(url: u)],
                  ),
                ],
                if (q.body.isNotEmpty) const SizedBox(height: 12),
                ...q.body,
              ],
            ),
          ),
        ),
      ),
      for (final w in q.below) SliverToBoxAdapter(child: w),
    ],
  );
}

/// Đầu câu dính: nền đặc, nội dung tối đa [maxLines] dòng + "…", chạm để xem
/// đủ; không cao quá 1/3 màn hình.
class StickyQuestionHeader extends StatelessWidget {
  final StickyQuestion question;
  static const maxLines = 3;

  const StickyQuestionHeader({super.key, required this.question});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final q = question;
    final style = theme.textTheme.bodyLarge?.copyWith(
      fontWeight: FontWeight.w500,
    );
    final maxHeight = MediaQuery.sizeOf(context).height / 3;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: DecoratedBox(
        // Nền đặc: chữ cuộn bên dưới không xuyên qua
        decoration: const BoxDecoration(
          color: AppColors.white,
          border: Border(bottom: BorderSide(color: AppColors.borderLight)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            DesignTokens.spacingMD,
            10,
            DesignTokens.spacingMD,
            10,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      q.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.primary600,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    for (final b in q.badges) ...[
                      const SizedBox(width: 8),
                      Flexible(child: b),
                    ],
                    const Spacer(),
                    ?q.action,
                  ],
                ),
                const SizedBox(height: 6),
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final painter = TextPainter(
                        text: TextSpan(text: q.content, style: style),
                        maxLines: maxLines,
                        textDirection: Directionality.of(context),
                        textScaler: MediaQuery.textScalerOf(context),
                      )..layout(maxWidth: c.maxWidth);
                      final long = painter.didExceedMaxLines;
                      painter.dispose();
                      final text = Text(
                        q.content,
                        maxLines: maxLines,
                        overflow: TextOverflow.ellipsis,
                        style: style,
                      );
                      if (!long) return text;
                      return InkWell(
                        onTap: () => _showFull(context),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Flexible(child: text),
                            Text(
                              'Chạm để xem đầy đủ',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.primary600,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showFull(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.white,
    builder: (context) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.75,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          ComponentTokens.bottomSheetPadding,
          0,
          ComponentTokens.bottomSheetPadding,
          ComponentTokens.bottomSheetPadding,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              question.label,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.primary600,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SelectableText(
              question.content,
              style: Theme.of(
                context,
              ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    ),
  );
}
