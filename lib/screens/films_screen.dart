import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/constants.dart';
import '../config/tmdb_config.dart';
import '../l10n/localization_context.dart';
import '../providers/settings_provider.dart';
import '../models/library_item.dart';
import '../models/tmdb_models.dart';
import '../providers/auth_provider.dart';
import '../providers/library_provider.dart';
import '../services/library_service.dart';
import '../services/tmdb_service.dart';
import '../sound/app_sounds.dart';
import '../theme/app_theme.dart';
import '../utils/title_loader.dart';
import '../widgets/animations.dart';
import '../widgets/app_page_route.dart';
import '../widgets/fade_in_entry.dart';
import '../widgets/poster_hero_tag.dart';
import '../widgets/round_check.dart';
import '../widgets/scrollable_center.dart';
import '../widgets/skeletons.dart';
import '../widgets/view_mode_toggle.dart';
import 'movie_detail_screen.dart';

enum _ViewMode { grid, list }

class _MovieRow {
  final LibraryItem item;
  final MovieDetails details;

  _MovieRow({required this.item, required this.details});
}

class FilmsScreen extends StatefulWidget {
  const FilmsScreen({super.key});

  @override
  State<FilmsScreen> createState() => _FilmsScreenState();
}

class _FilmsScreenState extends State<FilmsScreen>
    with SingleTickerProviderStateMixin {
  static const _prefsKey = 'films_view_mode';
  late final TabController _tabController;
  _ViewMode _viewMode = _ViewMode.grid;

  @override
  void initState() {
    super.initState();
    // Single tab, but keeps the TabBar header visually consistent with Séries.
    _tabController = TabController(length: 1, vsync: this);
    _loadViewMode();
  }

  Future<void> _loadViewMode() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    if (mounted && saved == _ViewMode.list.name) {
      setState(() => _viewMode = _ViewMode.list);
    }
  }

  Future<void> _toggleViewMode() async {
    final newMode = _viewMode == _ViewMode.grid
        ? _ViewMode.list
        : _ViewMode.grid;
    setState(() => _viewMode = newMode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, newMode.name);
  }

  Future<_MovieRow> _resolveRow(
    TmdbService tmdb,
    LibraryItem item,
    bool localOnly,
  ) async {
    final details = await tmdb.getMovieDetails(item.tmdbId, localOnly: localOnly);
    return _MovieRow(item: item, details: details);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsProvider>();
    // Unfiltered: keeps list identity stable so _ToWatchTab can skip
    // re-resolving on unrelated rebuilds (see didUpdateWidget below).
    final library = context.watch<LibraryProvider>();
    final libraryItems = library.items;
    final tmdb = context.read<TmdbService>();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 0,
        bottom: TabBarWithToggle(
          tabBar: TabBar(
            controller: _tabController,
            dividerColor: Colors.transparent,
            tabs: [Tab(text: context.tr('films.toWatch'))],
          ),
          toggle: ViewModeToggle(
            isGrid: _viewMode == _ViewMode.grid,
            onTap: _toggleViewMode,
          ),
        ),
      ),
      body: _ToWatchTab(
        libraryItems: libraryItems,
        isLoaded: library.isLoaded,
        tmdb: tmdb,
        resolveRow: _resolveRow,
        viewMode: _viewMode,
        onToggleViewMode: _toggleViewMode,
      ),
    );
  }
}

class _ToWatchTab extends StatefulWidget {
  final List<LibraryItem> libraryItems;
  // False until the library's first Firestore snapshot: an empty list then
  // means "not loaded yet", not "no films".
  final bool isLoaded;
  final TmdbService tmdb;
  final Future<_MovieRow> Function(TmdbService, LibraryItem, bool localOnly) resolveRow;
  final _ViewMode viewMode;
  final VoidCallback onToggleViewMode;

  const _ToWatchTab({
    required this.libraryItems,
    required this.isLoaded,
    required this.tmdb,
    required this.resolveRow,
    required this.viewMode,
    required this.onToggleViewMode,
  });

  @override
  State<_ToWatchTab> createState() => _ToWatchTabState();
}

class _ToWatchTabState extends State<_ToWatchTab> {
  static const _pageSize = AppConstants.filmsPageSize;

  final _scrollController = ScrollController();
  int _visibleCount = _pageSize;
  final Map<int, _MovieRow> _resolved = {};
  final Set<int> _settled = {};
  bool _showContent = false;
  // Hides a just-marked-watched row immediately instead of waiting for the
  // Firestore round-trip, so it doesn't feel laggy.
  final Set<int> _pendingWatchedIds = {};

  List<LibraryItem> get _movieItems =>
      widget.libraryItems.where((i) => i.type == 'movie').toList();

  bool _hasResolvedInitial = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    widget.tmdb.revision.addListener(_onTmdbRevision);
    _maybeResolveInitial();
  }

  // Resolving the empty placeholder list from before the library loaded
  // used to reveal the "no films" message, then fill in title by title.
  void _maybeResolveInitial() {
    if (_hasResolvedInitial || !widget.isLoaded) return;
    _hasResolvedInitial = true;
    _resolveAll(_movieItems, isInitial: true);
  }

  @override
  void didUpdateWidget(covariant _ToWatchTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasResolvedInitial) {
      _maybeResolveInitial();
      return;
    }
    // Only reresolve when the library itself changed, not on every rebuild.
    if (!identical(oldWidget.libraryItems, widget.libraryItems)) {
      _resolveAll(_movieItems, isInitial: false);
      _pendingWatchedIds.clear();
    }
  }

  void _onTmdbRevision() {
    if (_hasResolvedInitial && mounted) _resolveAll(_movieItems, isInitial: false);
  }

  @override
  void dispose() {
    widget.tmdb.revision.removeListener(_onTmdbRevision);
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  // Two passes (see loadTitles): what's on the device first, so the list
  // paints once and in order; then what's missing, from TMDB.
  Future<void> _resolveAll(List<LibraryItem> items, {required bool isInitial}) {
    final keys = items.map((i) => i.tmdbId).toSet();
    _resolved.removeWhere((k, _) => !keys.contains(k));
    _settled.removeWhere((k) => !keys.contains(k));

    final load = loadTitles<LibraryItem, _MovieRow>(
      items: items,
      resolve: (item, localOnly) => widget.resolveRow(widget.tmdb, item, localOnly),
      onResult: (item, row) {
        _resolved[item.tmdbId] = row;
        _settled.add(item.tmdbId);
      },
      onFailure: (item) => _settled.add(item.tmdbId),
      repaint: () {
        if (mounted) setState(() {});
      },
    );
    if (isInitial) {
      load.readyToShow.whenComplete(() {
        if (mounted) setState(() => _showContent = true);
      });
    }
    return load.done;
  }

  Future<void> _refresh() async {
    widget.tmdb.clearCache();
    await _resolveAll(_movieItems, isInitial: false);
  }

  void _onScroll() {
    final position = _scrollController.position;
    // Without the extent/bound guards this kept calling setState on every
    // scroll notification once the end was in view, even with nothing left
    // to reveal.
    if (!position.hasContentDimensions || position.maxScrollExtent <= 0) return;
    if (position.pixels < position.maxScrollExtent - 400) return;
    if (_visibleCount >= _movieItems.length) return;
    setState(() => _visibleCount += _pageSize);
  }

  Future<void> _toggleWatched(LibraryItem item, bool newValue) async {
    if (newValue) setState(() => _pendingWatchedIds.add(item.tmdbId));
    if (!newValue) AppSounds.play(context, Sfx.uncheck);
    final uid = context.read<AuthProvider>().user!.uid;
    try {
      await context.read<LibraryService>().markMovieWatched(
        uid: uid,
        tmdbId: item.tmdbId,
        watched: newValue,
      );
    } catch (_) {
      if (mounted && newValue)
        setState(() => _pendingWatchedIds.remove(item.tmdbId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(onRefresh: _refresh, child: _buildBody());
  }

  Widget _buildBody() {
    final movieItems = _movieItems;
    final skeleton = widget.viewMode == _ViewMode.grid
        ? const PosterGridSkeleton(childAspectRatio: 0.67)
        : const MediaListSkeleton();
    if (!widget.isLoaded) return skeleton;
    if (movieItems.isEmpty) {
      return ScrollableCenter(
        child: Text(
          context.tr('films.trackMovie'),
          style: TextStyle(color: context.colorTextSecondary),
        ),
      );
    }
    context.watch<SettingsProvider>();
    if (!_showContent) return skeleton;
    final rows =
        movieItems
            .map((i) => _resolved[i.tmdbId])
            .whereType<_MovieRow>()
            .where(
              (r) =>
                  !r.item.watched &&
                  !_pendingWatchedIds.contains(r.item.tmdbId),
            )
            .toList()
          ..sort((a, b) {
            final dateA = a.details.releaseDate ?? DateTime(0);
            final dateB = b.details.releaseDate ?? DateTime(0);
            return dateB.compareTo(dateA);
          });
    if (rows.isEmpty) {
      return ScrollableCenter(
        child: Text(
          context.tr('series.allCaughtUp'),
          style: TextStyle(color: context.colorTextSecondary),
        ),
      );
    }
    final visible = rows.take(_visibleCount).toList();
    return AnimatedViewSwitcher(
      child: widget.viewMode == _ViewMode.grid
          ? _buildGrid(visible)
          : _buildList(visible),
    );
  }

  Widget _buildGrid(List<_MovieRow> visible) {
    return GridView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(2),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        childAspectRatio: 0.67,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final row = visible[index];
        return FadeInEntry(
          index: index,
          child: GestureDetector(
            onTap: () {
              Navigator.of(context).push(
                appRoute(
                  builder: (_) => MovieDetailScreen(libraryItem: row.item),
                ),
              );
            },
            child: Hero(
              tag: posterHeroTag('movie', row.item.tmdbId),
              child: row.details.posterPath != null
                  ? CachedNetworkImage(
                      imageUrl:
                          '${TmdbConfig.imageBaseUrlMedium}${row.details.posterPath}',
                      fit: BoxFit.cover,
                    )
                  : Container(
                      color: context.colorSurfaceVariant,
                      alignment: Alignment.center,
                      child: Icon(
                        Icons.movie,
                        color: context.colorTextSecondary,
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildList(List<_MovieRow> visible) {
    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: visible.length,
      itemBuilder: (context, index) {
        final row = visible[index];
        final isAnimatingOut = _pendingWatchedIds.contains(row.item.tmdbId);
        final parts = <String>[
          if (row.details.runtime > 0)
            '${row.details.runtime ~/ 60} h ${row.details.runtime % 60} m',
          if (row.details.genres.isNotEmpty) row.details.genres.join(', '),
        ];
        return AnimatedOpacity(
          opacity: isAnimatingOut ? 0 : 1,
          duration: const Duration(milliseconds: 300),
          child: AnimatedSlide(
            offset: isAnimatingOut ? const Offset(1, 0) : Offset.zero,
            duration: const Duration(milliseconds: 300),
            child: InkWell(
              onTap: () {
                Navigator.of(context).push(
                  appRoute(
                    builder: (_) => MovieDetailScreen(libraryItem: row.item),
                  ),
                );
              },
              child: Container(
                color: context.colorSurface,
                margin: const EdgeInsets.only(bottom: 2),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: SizedBox(
                        width: 56,
                        height: 78,
                        child: Hero(
                          tag: posterHeroTag('movie', row.item.tmdbId),
                          child: row.details.posterPath != null
                              ? CachedNetworkImage(
                                  imageUrl:
                                      '${TmdbConfig.imageBaseUrlTiny}${row.details.posterPath}',
                                  fit: BoxFit.cover,
                                )
                              : Container(
                                  color: context.colorSurfaceVariant,
                                  child: Icon(
                                    Icons.movie,
                                    color: context.colorTextSecondary,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            row.details.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (parts.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              parts.join(' • '),
                              style: TextStyle(
                                color: context.colorTextSecondary,
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    RoundCheck(
                      checked: false,
                      onTap: () => _toggleWatched(row.item, true),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
