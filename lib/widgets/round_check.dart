import 'package:flutter/material.dart';
import '../ambiance/ambiance.dart';
import '../ambiance/ambiance_decor.dart';
import '../sound/app_sounds.dart';
import '../theme/app_theme.dart';

class RoundCheck extends StatelessWidget {
  final bool checked;
  final VoidCallback? onTap;

  const RoundCheck({super.key, required this.checked, this.onTap});

  @override
  Widget build(BuildContext context) {
    final done = context.ambiance == Ambiance.none ? Colors.greenAccent.shade400 : context.colorAccent;
    return GestureDetector(
      onTap: onTap == null
          ? null
          : () {
              // Unticking often asks something first: whoever does it plays its
              // sound.
              if (!checked) {
                AppSounds.play(context, Sfx.check);
                playAmbianceBurst(context);
              }
              onTap!();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: checked ? done : Colors.transparent,
          border: Border.all(
            color: checked ? done : context.colorTextSecondary,
            width: 2,
          ),
        ),
        child: Center(
          child: AnimatedScale(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutBack,
            scale: checked ? 1 : 0,
            child: const Icon(Icons.check, color: Colors.black, size: 18),
          ),
        ),
      ),
    );
  }
}
