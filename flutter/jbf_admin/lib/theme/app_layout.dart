import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Aides de recadrage mobile partagées dans l'application.
class AppLayout {
  static const double desktopBreakpoint = 960;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= desktopBreakpoint;

  static bool isCompact(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 450;

  static double pagePadding(BuildContext context) =>
      isCompact(context) ? 16.0 : 24.0;

  static double dialogWidth(BuildContext context, [double preferred = 480]) {
    final maxWidth = MediaQuery.sizeOf(context).width - 32;
    if (maxWidth <= 0) return preferred;
    return math.min(preferred, maxWidth);
  }

  static MediaQueryData clampText(MediaQueryData data) {
    return data.copyWith(
      textScaler: data.textScaler.clamp(minScaleFactor: 0.85, maxScaleFactor: 1.15),
    );
  }
}
