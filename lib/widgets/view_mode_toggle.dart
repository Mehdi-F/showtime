import 'package:flutter/material.dart';
import '../l10n/localization_context.dart';
import '../theme/app_theme.dart';

/// Grid/list view switcher. It used to float over the scrolling content,
/// where it covered the first row (a poster, a day's episode count); it now
/// sits at the end of the tab bar.
class ViewModeToggle extends StatelessWidget {
  final bool isGrid;
  final VoidCallback onTap;

  const ViewModeToggle({super.key, required this.isGrid, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final label = context.tr(isGrid ? 'view.showList' : 'view.showGrid');
    return IconButton(
      onPressed: onTap,
      tooltip: label,
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
        child: Icon(
          isGrid ? Icons.view_agenda_outlined : Icons.grid_view_rounded,
          key: ValueKey(isGrid),
          size: 22,
          color: context.colorTextPrimary,
        ),
      ),
    );
  }
}

/// A tab bar with the view toggle at its end, for an AppBar's `bottom`.
class TabBarWithToggle extends StatelessWidget implements PreferredSizeWidget {
  final TabBar tabBar;
  final Widget toggle;

  const TabBarWithToggle({super.key, required this.tabBar, required this.toggle});

  @override
  Size get preferredSize => tabBar.preferredSize;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Theme.of(context).dividerTheme.color ?? Colors.transparent)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 48),
          Expanded(child: tabBar),
          SizedBox(width: 48, child: Center(child: toggle)),
        ],
      ),
    );
  }
}
