import 'package:flutter/material.dart';

/// A font-aware breakpoint in logical pixels; Windows DPI is already applied
/// to logical dimensions by Flutter. Never modify the user's TextScaler.
class AdaptiveLayout {
  static double fontScale(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(14) / 14;

  static bool usesCompactNavigation(double width, double scale) =>
      width < 1080 * scale;

  static bool stacksRegister(double width, double scale) =>
      width < 960 * scale;

  static int attendanceColumns(double width, double scale, int requested) {
    final fit = ((width - 20) / (160 * scale)).floor().clamp(1, 5).toInt();
    return requested == 0 ? fit : requested.clamp(1, fit).toInt();
  }
}

/// Screens with a bounded-height table remain scrollable when text/controls
/// require more vertical space than a small desktop window can provide.
class AdaptivePageFrame extends StatelessWidget {
  const AdaptivePageFrame({super.key, required this.child, this.minimumHeight = 560});
  final Widget child;
  final double minimumHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, bounds) {
      final scale = AdaptiveLayout.fontScale(context);
      final height = bounds.maxHeight.clamp(minimumHeight * scale, double.infinity).toDouble();
      return SingleChildScrollView(
        child: SizedBox(width: bounds.maxWidth, height: height, child: child),
      );
    });
  }
}
