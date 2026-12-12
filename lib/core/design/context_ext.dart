import 'package:flutter/material.dart';
import 'package:tidy/core/design/tokens/app_color_tokens.dart';
import 'package:tidy/core/design/tokens/app_layout.dart';
import 'package:tidy/core/design/tokens/app_motion.dart';
import 'package:tidy/core/design/tokens/app_typography.dart';

/// Token accessors. `context.colors.surface` instead of importing statics.
extension AppThemeContext on BuildContext {
  AppColorTokens get colors =>
      Theme.of(this).extension<AppColorTokens>() ?? AppColorTokens.dark();

  AppTypography get text =>
      Theme.of(this).extension<AppTypography>() ??
      AppTypography.from(AppColorTokens.dark());

  AppMotion get motion =>
      Theme.of(this).extension<AppMotion>() ?? const AppMotion(reduced: false);

  /// Window-size-dependent measurements. See [AppLayout].
  AppLayout get layout => AppLayout.of(MediaQuery.sizeOf(this));

  bool get isDarkTheme => Theme.of(this).brightness == Brightness.dark;
}
