import 'package:flutter/material.dart';

import '../design_system/app_colors.dart';
import '../design_system/component_tokens.dart';
import '../design_system/design_tokens.dart';

enum AppButtonVariant { primary, secondary, outline, text, danger, neutral }

/// Nút chuẩn của app (có loading, icon, gradient thương hiệu).
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;
  final IconData? icon;
  final bool expand;
  final bool small;

  /// Kiểu nút cũ (gradient thương hiệu, bo 12, cao 52) - dùng riêng cho màn
  /// Đăng nhập. Các màn còn lại dùng kiểu phẳng giống Facebook.
  final bool classic;

  /// Lề trái/phải bên trong nút; null = theo [small].
  final double? horizontalPadding;

  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
    this.icon,
    this.expand = true,
    this.small = false,
    this.classic = false,
    this.horizontalPadding,
  });

  static const double _iconSize = 22;
  static const double _iconGap = 8;

  bool get _enabled => onPressed != null && !loading;

  double get _padding => horizontalPadding ?? (small ? 16 : 24);

  TextStyle? _labelStyle(BuildContext context) => Theme.of(context)
      .textTheme
      .labelLarge
      ?.copyWith(fontSize: small ? 13 : 15, fontWeight: FontWeight.w700);

  /// Bề ngang tối thiểu để nhãn hiện trọn một dòng, theo cỡ chữ của máy. Dùng
  /// khi cần quyết định xếp các nút ngang hay dọc.
  double widthForFullLabel(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: _labelStyle(context)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final text = painter.width;
    painter.dispose();
    // 2: viền 1 px mỗi bên của kiểu outline
    return (text + (icon == null ? 0 : _iconSize + _iconGap) + _padding * 2 + 2)
        .ceilToDouble();
  }

  @override
  Widget build(BuildContext context) {
    final height = classic
        ? 52.0
        : small
        ? ComponentTokens.buttonHeightSmall
        : ComponentTokens.buttonHeight;
    final radius = BorderRadius.circular(
      classic ? DesignTokens.radiusMD : ComponentTokens.buttonRadius,
    );

    final (fg, bg, border, gradient) = switch (variant) {
      AppButtonVariant.primary => (
        AppColors.white,
        AppColors.primary600,
        null,
        classic ? AppColors.brandGradient : null,
      ),
      AppButtonVariant.neutral => (
        AppColors.textPrimary,
        AppColors.chip,
        null,
        null,
      ),
      AppButtonVariant.secondary => (
        AppColors.primary700,
        AppColors.primary50,
        null,
        null,
      ),
      AppButtonVariant.outline => (
        AppColors.primary600,
        AppColors.transparent,
        AppColors.primary600,
        null,
      ),
      AppButtonVariant.text => (
        AppColors.primary600,
        AppColors.transparent,
        null,
        null,
      ),
      AppButtonVariant.danger => (AppColors.white, AppColors.error, null, null),
    };

    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
          )
        else ...[
          if (icon != null) ...[
            Icon(icon, size: _iconSize, color: fg),
            const SizedBox(width: _iconGap),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _labelStyle(context)?.copyWith(color: fg),
            ),
          ),
        ],
      ],
    );

    return Opacity(
      opacity: _enabled || loading ? 1 : DesignTokens.opacityDisabled + 0.4,
      child: SizedBox(
        height: height,
        width: expand ? double.infinity : null,
        child: Material(
          color: AppColors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              gradient: gradient,
              color: gradient == null ? bg : null,
              borderRadius: radius,
              border: border == null ? null : Border.all(color: border),
              boxShadow:
                  variant == AppButtonVariant.primary && _enabled && !small
                  ? DesignTokens.shadowBrand
                  : null,
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: _enabled ? onPressed : null,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: _padding),
                child: content,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
