// lib/screen_fit.dart
import 'package:flutter/material.dart';

/// Scales large landscape screens so they behave as if 800 units tall.
class ScreenFit extends StatelessWidget {
  final Widget child;
  const ScreenFit({super.key, required this.child});

  static const double designHeight = 800; // bigger number = smaller UI

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width < 900 || mq.size.height < 500) return child;
    final s = (mq.size.height / designHeight).clamp(0.65, 2.0).toDouble();
    final size = mq.size / s;
    return FittedBox(
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: MediaQuery(
          data: mq.copyWith(
            size: size,
            padding: mq.padding / s,
            viewPadding: mq.viewPadding / s,
            viewInsets: mq.viewInsets / s,
          ),
          child: child,
        ),
      ),
    );
  }
}
