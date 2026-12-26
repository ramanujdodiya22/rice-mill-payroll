import 'package:flutter/material.dart';

/// Gives wide tables enough room for their contents and allows horizontal scroll.
class ResponsiveTable extends StatelessWidget {
  const ResponsiveTable({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, bounds) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: bounds.hasBoundedWidth ? bounds.maxWidth : 0),
          child: child,
        ),
      );
    });
  }
}
