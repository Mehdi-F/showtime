import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';

/// Applies the "always animate" setting to everything below, over what the
/// device asks for.
class MotionSetting extends StatelessWidget {
  final Widget child;

  const MotionSetting({super.key, required this.child});

  /// Whether the device itself asks for fewer animations.
  static bool reducedByDevice(BuildContext context) =>
      View.of(context).platformDispatcher.accessibilityFeatures.disableAnimations;

  @override
  Widget build(BuildContext context) {
    final always = context.select<SettingsProvider, bool>((s) => s.alwaysAnimate);
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: always ? media.copyWith(disableAnimations: false) : media,
      child: child,
    );
  }
}
