import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../ambiance/ambiance.dart';
import '../ambiance/ambiance_decor.dart';
import '../sound/app_sounds.dart';
import '../widgets/offline_banner.dart';
import '../l10n/localization_context.dart';
import '../providers/settings_provider.dart';
import 'series_screen.dart';
import 'films_screen.dart';
import 'search_screen.dart';
import 'profile_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 3;
  late final Set<int> _visited = {_index};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppSounds.warmUp(context.ambiance);
  }

  static const _screens = [
    SeriesScreen(),
    FilmsScreen(),
    SearchScreen(),
    ProfileScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsProvider>(); // Rebuild on language change
    return Scaffold(
      body: Column(
        children: [
          const OfflineBanner(),
          Expanded(
            child: IndexedStack(
              index: _index,
              children: [
                // Animations rest while their tab is hidden.
                for (var i = 0; i < _screens.length; i++)
                  TickerMode(
                    enabled: i == _index,
                    child: _visited.contains(i) ? _screens[i] : const SizedBox.shrink(),
                  ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AmbianceStrip(),
          NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() {
              _index = i;
              _visited.add(i);
            }),
            destinations: [
              // Filled icon for the current tab, so the selection doesn't rest on
              // colour alone.
              NavigationDestination(
                icon: const Icon(Icons.tv_outlined),
                selectedIcon: const Icon(Icons.tv),
                label: context.tr('nav.series'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.movie_outlined),
                selectedIcon: const Icon(Icons.movie),
                label: context.tr('nav.films'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.search),
                selectedIcon: const Icon(Icons.manage_search),
                label: context.tr('nav.explore'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.person_outline),
                selectedIcon: const Icon(Icons.person),
                label: context.tr('nav.profile'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
