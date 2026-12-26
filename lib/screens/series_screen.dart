import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/tmdb_config.dart';
import '../config/constants.dart';
import '../l10n/localization_context.dart';
import '../utils/concurrency.dart';
import '../utils/title_loader.dart';
import '../utils/date_utils.dart';
import '../providers/settings_provider.dart';
import '../logic/rewatch.dart';
import '../logic/up_next.dart';
import '../models/library_item.dart';
import '../models/tmdb_models.dart';
import '../providers/auth_provider.dart';
import '../providers/library_provider.dart';
import '../services/library_service.dart';
import '../services/tmdb_service.dart';
import '../sound/app_sounds.dart';
import '../theme/app_theme.dart';
import '../widgets/animated_progress_bar.dart';
import '../widgets/app_page_route.dart';
import '../widgets/episode_detail_sheet.dart';
import '../widgets/fade_in_entry.dart';
import '../widgets/poster_hero_tag.dart';
import '../widgets/rewatch_widgets.dart';
import '../widgets/round_check.dart';
import '../widgets/scrollable_center.dart';
import '../widgets/skeletons.dart';
import '../widgets/animations.dart';
import '../widgets/view_mode_toggle.dart';
import 'show_detail_screen.dart';

enum _ViewMode { list, grid }

String _dayGroupLabel(BuildContext context, DateTime date) {
  final diff = daysUntil(date);
  if (diff == 0) return context.tr('day.today');
  if (diff == -1) return context.tr('day.yesterday');
  if (diff == 1) return context.tr('day.tomorrow');
  if (diff > 1 && diff <= 6) {
    final weekdays = context.getWeekdays();
    return weekdays[date.weekday - 1];
  }
  final months = context.getMonths();
  return '${date.day} ${months[date.month - 1]}';
}

class _ShowEpisodesData {
  final LibraryItem item;
  final String showTitle;
  final String? posterPath;
  final EpisodeRef? nextEpisode;
  final int extraUnwatched;
  final int totalEpisodeCount;
  final bool isEnded;
  final bool isCancelled;
  final List<EpisodeRef> allEpisodes;

  /// Next episode of the rewatch in progress, if there is one.
  final EpisodeRef? nextRewatch;

  _ShowEpisodesData({
    required this.item,
    required this.showTitle,
    required this.posterPath,
    required this.nextEpisode,
    required this.extraUnwatched,
    required this.totalEpisodeCount,
    required this.isEnded,
    required this.isCancelled,
    required this.allEpisodes,
    this.nextRewatch,
  });

  int get watchedEpisodesCount =>
      item.watchedEpisodes.values.where((w) => w).length;

  double get rewatchRatio {
    final run = item.rewatch;
    if (run == null) return 0;
    final total = run.done.length + run.left.length;
    return total == 0 ? 0 : run.done.length / total;
  }

  String get rewatchCount {
    final run = item.rewatch;
    return run == null ? '' : '${run.done.length}/${run.done.length + run.left.length}';
  }

  /// See [showsNewEpisodeDuring]: while a show is being rewatched, only a
  /// newly released episode brings it back among the shows to continue.
  bool get showsNextEpisode {
    final next = nextEpisode;
    if (next == null) return false;
    final run = nextRewatch == null ? null : item.rewatch;
    return run == null || showsNewEpisodeDuring(run, next);
  }
}

class _HistoryEntry {
  final _ShowEpisodesData show;
  final EpisodeRef episode;
  final DateTime watchedAt;

  _HistoryEntry({
    required this.show,
    required this.episode,
    required this.watchedAt,
  });
}

/// A watched episode's identity + timestamp, built from local LibraryItem
/// data with no TMDB call needed.
class _HistorySkeletonEntry {
  final LibraryItem item;
  final int seasonNumber;
  final int episodeNumber;
  final DateTime watchedAt;

  _HistorySkeletonEntry({
    required this.item,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.watchedAt,
  });
}

final _episodeKeyPattern = RegExp(r'^s(\d+)e(\d+)$');

class _ProgressInfo {
  final double ratio;
  final Color color;

  _ProgressInfo(this.ratio, this.color);
}

_ProgressInfo? _progressInfo(BuildContext context, _ShowEpisodesData d) {
  if (d.totalEpisodeCount <= 0) return null;
  final ratio = d.watchedEpisodesCount / d.totalEpisodeCount;
  if (ratio >= 1.0) {
    return _ProgressInfo(
      1.0,
      d.isEnded ? watchedSeriesColor(isCancelled: d.isCancelled) : Colors.green,
    );
  }
  return _ProgressInfo(ratio, context.colorAccent);
}

class _CalendarRow {
  final LibraryItem item;
  final String showTitle;
  final String? posterPath;
  final NextEpisode episode;

  _CalendarRow({
    required this.item,
    required this.showTitle,
    required this.posterPath,
    required this.episode,
  });
}

class SeriesScreen extends StatefulWidget {
  const SeriesScreen({super.key});

  @override
  State<SeriesScreen> createState() => _SeriesScreenState();
}

class _SeriesScreenState extends State<SeriesScreen>
    with SingleTickerProviderStateMixin {
  static const _prefsKey = 'series_view_mode';
  late final TabController _tabController;
  _ViewMode _viewMode = _ViewMode.list;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadViewMode();
  }

  Future<void> _loadViewMode() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefsKey);
    if (mounted && saved == _ViewMode.grid.name) {
      setState(() => _viewMode = _ViewMode.grid);
    }
  }

  Future<void> _toggleViewMode() async {
    final newMode = _viewMode == _ViewMode.list
        ? _ViewMode.grid
        : _ViewMode.list;
    setState(() => _viewMode = newMode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, newMode.name);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<LibraryItem>? _tvItemsCache;
  List<LibraryItem>? _tvItemsSource;

  // Filtering inline in build() handed the tabs a brand new list on every
  // rebuild, so their own caches (and the didUpdateWidget identity check
  // that triggers a re-resolve) saw a change even when the library hadn't
  // moved. Keyed on the provider list's identity instead.
  List<LibraryItem> _tvItems(List<LibraryItem> all) {
    if (_tvItemsCache != null && identical(_tvItemsSource, all)) {
      return _tvItemsCache!;
    }
    _tvItemsSource = all;
    return _tvItemsCache = all.where((i) => i.type == 'tv').toList();
  }

  Future<_ShowEpisodesData> _resolveShowEpisodes(
    TmdbService tmdb,
    LibraryItem item,
    bool localOnly,
  ) async {
    final details = await tmdb.getTvDetails(item.tmdbId, localOnly: localOnly);
    final episodesBySeason = List<List<EpisodeRef>?>.filled(
      details.seasons.length,
      null,
    );
    await forEachBounded(List.generate(details.seasons.length, (i) => i), 4, (
      i,
    ) async {
      final seasonDetails = await tmdb.getSeasonDetails(
        item.tmdbId,
        details.seasons[i].seasonNumber,
        localOnly: localOnly,
      );
      episodesBySeason[i] = seasonDetails.episodes;
    });
    final allEpisodes = <EpisodeRef>[
      for (final episodes in episodesBySeason)
        if (episodes != null) ...episodes,
    ];
    final now = DateTime.now();
    final next = nextUnwatchedEpisode(
      episodesInOrder: allEpisodes,
      watchedEpisodes: item.watchedEpisodes,
      now: now,
    );
    final unwatchedCount = allEpisodes.where((e) {
      if (item.watchedEpisodes[e.key] == true) return false;
      if (e.airDate != null && e.airDate!.isAfter(now)) return false;
      return true;
    }).length;
    return _ShowEpisodesData(
      item: item,
      showTitle: details.name,
      posterPath: details.posterPath,
      nextEpisode: next,
      extraUnwatched: next == null ? 0 : unwatchedCount - 1,
      totalEpisodeCount: allEpisodes.length,
      isEnded: details.isEnded,
      isCancelled: details.isCancelled,
      allEpisodes: allEpisodes,
      nextRewatch: item.rewatch == null
          ? null
          : remainingRewatch(
              run: item.rewatch!,
              episodesInOrder: allEpisodes,
              watchedEpisodes: item.watchedEpisodes,
            ).firstOrNull,
    );
  }

  Future<_CalendarRow?> _resolveCalendarRow(
    TmdbService tmdb,
    LibraryItem item,
    bool localOnly,
  ) async {
    final details = await tmdb.getTvDetails(item.tmdbId, localOnly: localOnly);
    final next = details.nextEpisodeToAir;
    if (next == null) return null;
    return _CalendarRow(
      item: item,
      showTitle: details.name,
      posterPath: details.posterPath,
      episode: next,
    );
  }

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsProvider>();
    final library = context.watch<LibraryProvider>();
    final tvItems = _tvItems(library.items);
    final tmdb = context.read<TmdbService>();

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 0,
        bottom: TabBarWithToggle(
          tabBar: TabBar(
            controller: _tabController,
            dividerColor: Colors.transparent,
            tabs: [
              Tab(text: context.tr('series.toWatch')),
              Tab(text: context.tr('series.upcoming')),
            ],
          ),
          toggle: ViewModeToggle(
            isGrid: _viewMode == _ViewMode.grid,
            onTap: _toggleViewMode,
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _ToWatchTab(
            tvItems: tvItems,
            isLoaded: library.isLoaded,
            tmdb: tmdb,
            resolveRow: _resolveShowEpisodes,
            viewMode: _viewMode,
            onToggleViewMode: _toggleViewMode,
          ),
          _UpcomingTab(
            tvItems: tvItems,
            isLoaded: library.isLoaded,
            tmdb: tmdb,
            resolveRow: _resolveCalendarRow,
            viewMode: _viewMode,
            onToggleViewMode: _toggleViewMode,
          ),
        ],
      ),
    );
  }
}

class _ToWatchTab extends StatefulWidget {
  final List<LibraryItem> tvItems;
  // False until the library's first Firestore snapshot: an empty list then
  // means "not loaded yet", not "no shows".
  final bool isLoaded;
  final TmdbService tmdb;
  final Future<_ShowEpisodesData> Function(TmdbService, LibraryItem, bool localOnly) resolveRow;
  final _ViewMode viewMode;
  final VoidCallback onToggleViewMode;

  const _ToWatchTab({
    required this.tvItems,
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
  static const _pageSize = 20;

  static const _historyPageSize = 15;
  int _historyVisibleCount = 0;
  bool _historyLoadingMore = false;
  bool _historyExpanded = false;

  final Map<int, _ShowEpisodesData> _resolved = {};
  final Set<int> _settled = {};
  bool _showContent = false;
  int _visibleCount = _pageSize;
  final _scrollController = ScrollController();

  List<LibraryItem>? _sortedCache;
  List<LibraryItem>? _sortedCacheSource;

  // Re-sorted on every build, and build runs on every scroll-driven
  // setState. Cached against the item list's identity, which is what
  // changes when the library provider emits.
  List<LibraryItem> _sortedItems() {
    if (_sortedCache != null && identical(_sortedCacheSource, widget.tvItems)) {
      return _sortedCache!;
    }
    final sorted = widget.tvItems.toList();
    sorted.sort((a, b) {
      // Rewatches first, so they're always within the first page.
      if ((a.rewatch == null) != (b.rewatch == null)) {
        return a.rewatch == null ? 1 : -1;
      }
      return (b.lastActivityAt ?? b.addedAt).compareTo(
        a.lastActivityAt ?? a.addedAt,
      );
    });
    _sortedCacheSource = widget.tvItems;
    return _sortedCache = sorted;
  }

  bool _hasResolvedInitial = false;

  @override
  void initState() {
    super.initState();
    widget.tmdb.revision.addListener(_onTmdbRevision);
    _maybeResolveInitial();
  }

  // Resolving the empty placeholder list from before the library loaded
  // used to reveal the "add a show" message, then fill in show by show.
  void _maybeResolveInitial() {
    if (_hasResolvedInitial || !widget.isLoaded) return;
    _hasResolvedInitial = true;
    _resolveVisible(isInitial: true);
  }

  @override
  void didUpdateWidget(covariant _ToWatchTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasResolvedInitial) {
      _maybeResolveInitial();
      return;
    }
    // Only when the library itself changed — not on a view-mode toggle or
    // any other rebuild of the parent.
    if (!identical(oldWidget.tvItems, widget.tvItems)) {
      _resolveVisible(isInitial: false);
    }
  }

  void _onTmdbRevision() {
    if (_hasResolvedInitial && mounted) _resolveVisible(isInitial: false);
  }

  @override
  void dispose() {
    widget.tmdb.revision.removeListener(_onTmdbRevision);
    _scrollController.dispose();
    super.dispose();
  }

  // Loading on scroll meant the list grew under the thumb and the position
  // shifted mid-gesture; it also fired repeatedly while the rebuild caught
  // up. The next page is requested explicitly instead.
  bool _loadingMoreItems = false;

  bool get _hasMoreItems => _visibleCount < widget.tvItems.length;

  void _growVisibleCount() {
    if (_loadingMoreItems || !_hasMoreItems) return;
    setState(() {
      _loadingMoreItems = true;
      _visibleCount += _pageSize;
    });
    _resolveVisible(isInitial: false).whenComplete(() {
      if (mounted) setState(() => _loadingMoreItems = false);
    });
  }

  Widget _loadMoreRow(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Center(
        child: _loadingMoreItems
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : OutlinedButton(
                onPressed: _growVisibleCount,
                child: Text(context.tr('common.loadMore')),
              ),
      ),
    );
  }

  Future<void> _resolveVisible({required bool isInitial}) {
    final allIds = widget.tvItems.map((i) => i.tmdbId).toSet();
    _resolved.removeWhere((k, _) => !allIds.contains(k));
    _settled.removeWhere((k) => !allIds.contains(k));

    // Two passes (see loadTitles): shows whose episodes are on the device
    // first, so the list paints once and in order; then the rest from TMDB.
    final visible = _sortedItems().take(_visibleCount).toList();
    final load = loadTitles<LibraryItem, _ShowEpisodesData>(
      items: visible,
      resolve: (item, localOnly) => widget.resolveRow(widget.tmdb, item, localOnly),
      onResult: (item, data) {
        _resolved[item.tmdbId] = data;
        _settled.add(item.tmdbId);
      },
      onFailure: (item) => _settled.add(item.tmdbId),
      repaint: () {
        if (mounted) setState(() {});
      },
      // Each show is a details call plus one per season.
      networkConcurrency: 5,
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
    await _resolveVisible(isInitial: false);
  }

  List<_HistorySkeletonEntry>? _historyCache;
  List<LibraryItem>? _historyCacheSource;

  // This walks every watched episode of every show — tens of thousands of
  // entries on a large library — runs a regex on each and then sorts. Doing
  // that on every build is what made scrolling stutter.
  List<_HistorySkeletonEntry> _historySkeleton() {
    if (_historyCache != null &&
        identical(_historyCacheSource, widget.tvItems)) {
      return _historyCache!;
    }
    final entries = <_HistorySkeletonEntry>[];
    for (final item in widget.tvItems) {
      for (final e in item.episodeWatchedAt.entries) {
        final match = _episodeKeyPattern.firstMatch(e.key);
        if (match == null) continue;
        entries.add(
          _HistorySkeletonEntry(
            item: item,
            seasonNumber: int.parse(match.group(1)!),
            episodeNumber: int.parse(match.group(2)!),
            watchedAt: e.value,
          ),
        );
      }
    }
    entries.sort((a, b) => b.watchedAt.compareTo(a.watchedAt));
    _historyCacheSource = widget.tvItems;
    return _historyCache = entries;
  }

  Future<void> _loadMoreHistory() async {
    if (_historyLoadingMore) return;
    final skeleton = _historySkeleton();
    if (_historyVisibleCount >= skeleton.length) return;
    setState(() => _historyLoadingMore = true);
    final newCount = (_historyVisibleCount + _historyPageSize).clamp(
      0,
      skeleton.length,
    );
    final needed = {
      for (final s in skeleton.sublist(_historyVisibleCount, newCount))
        if (!_resolved.containsKey(s.item.tmdbId)) s.item.tmdbId: s.item,
    }.values.toList();
    await forEachBounded(needed, 4, (item) async {
      try {
        final data = await widget.resolveRow(widget.tmdb, item, false);
        if (mounted) setState(() => _resolved[item.tmdbId] = data);
      } catch (_) {}
    });
    if (mounted) {
      setState(() {
        _historyVisibleCount = newCount;
        _historyLoadingMore = false;
      });
    }
  }

  // Oldest-of-the-batch first, so the most recently watched entry sits next
  // to "à voir" and older ones stack upward above it.
  List<_HistoryEntry> _resolvedHistoryEntries() {
    final skeleton = _historySkeleton();
    final entries = <_HistoryEntry>[];
    for (final s in skeleton.take(_historyVisibleCount).toList().reversed) {
      final show = _resolved[s.item.tmdbId];
      if (show == null) continue;
      final key = 's${s.seasonNumber}e${s.episodeNumber}';
      EpisodeRef? ep;
      for (final e in show.allEpisodes) {
        if (e.key == key) {
          ep = e;
          break;
        }
      }
      if (ep == null) continue;
      entries.add(
        _HistoryEntry(show: show, episode: ep, watchedAt: s.watchedAt),
      );
    }
    return entries;
  }

  Future<void> _toggleEpisode(
    BuildContext context,
    LibraryItem item,
    int season,
    int episode,
    bool newValue,
  ) {
    if (!newValue) AppSounds.play(context, Sfx.uncheck);
    final uid = context.read<AuthProvider>().user!.uid;
    return context.read<LibraryService>().markEpisodeWatched(
      uid: uid,
      tmdbId: item.tmdbId,
      season: season,
      episode: episode,
      watched: newValue,
    );
  }

  /// Ticks (or unticks) an episode of the rewatch in progress. Works from
  /// the latest saved state: the episode sheet can stay open across several
  /// ticks, long after [d] was built.
  Future<void> _setRewatched(
    BuildContext context,
    _ShowEpisodesData d,
    EpisodeRef ep,
    bool rewatched,
  ) async {
    final item = widget.tvItems.where((i) => i.tmdbId == d.item.tmdbId).firstOrNull ?? d.item;
    final run = item.rewatch;
    if (run == null || !run.covers(ep.key)) return;
    final change = rewatched
        ? tickRewatch(
            run: run,
            keys: [ep.key],
            episodesInOrder: d.allEpisodes,
            watchedEpisodes: item.watchedEpisodes,
            counts: item.episodeRewatchCounts,
            watchedAt: item.episodeWatchedAt,
            completedRewatches: item.completedRewatches,
            now: DateTime.now(),
          )
        : untickRewatch(run: run, keys: [ep.key], counts: item.episodeRewatchCounts);
    if (change.counts.isEmpty) return;
    if (!rewatched) AppSounds.play(context, Sfx.uncheck);
    if (change.finished) AppSounds.play(context, Sfx.complete);
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.tr('rewatch.saveFailed');
    if (change.finished) {
      final times = change.completedRewatches;
      messenger.showSnackBar(SnackBar(
        content: Text(
          times == null
              ? '${d.showTitle} : ${context.tr('rewatch.finished')}'
              : '${d.showTitle} : ${context.tr('rewatch.finished')} '
                  '${context.tr('rewatch.timesWatched').replaceAll('{n}', '${times + 1}')}.',
        ),
      ));
    }
    try {
      await context.read<LibraryService>().applyRewatchChange(
        uid: context.read<AuthProvider>().user!.uid,
        tmdbId: item.tmdbId,
        change: change,
      );
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    context.watch<SettingsProvider>();
    if (!widget.isLoaded) {
      return const PosterGridSkeleton(childAspectRatio: 0.67);
    }
    if (widget.tvItems.isEmpty) {
      return ScrollableCenter(
        child: Text(
          context.tr('series.trackShow'),
          style: TextStyle(color: context.colorTextSecondary),
        ),
      );
    }
    if (!_showContent) {
      return const PosterGridSkeleton(childAspectRatio: 0.67);
    }
    final data = _sortedItems()
        .take(_visibleCount)
        .map((i) => _resolved[i.tmdbId])
        .whereType<_ShowEpisodesData>()
        .toList();
    final now = DateTime.now();

    final notStarted = <_ShowEpisodesData>[];
    final withNext = <_ShowEpisodesData>[];

    for (final d in data) {
      if (d.watchedEpisodesCount == 0) {
        notStarted.add(d);
      } else if (d.showsNextEpisode) {
        withNext.add(d);
      }
    }
    // Already ordered by last activity.
    final rewatching = data.where((d) => d.nextRewatch != null).toList();

    final active = <_ShowEpisodesData>[];
    final stale = <_ShowEpisodesData>[];
    for (final d in withNext) {
      final lastActivity = d.item.lastActivityAt;
      if (lastActivity == null ||
          now.difference(lastActivity) > AppConstants.staleSeriesDuration) {
        stale.add(d);
      } else {
        active.add(d);
      }
    }
    active.sort((a, b) {
      final aDate = a.nextEpisode!.airDate;
      final bDate = b.nextEpisode!.airDate;
      if (aDate == null && bDate == null) return 0;
      if (aDate == null) return 1;
      if (bDate == null) return -1;
      return bDate.compareTo(aDate);
    });

    notStarted.sort((a, b) => (b.item.addedAt).compareTo(a.item.addedAt));

    final hasAnyHistory = _historySkeleton().isNotEmpty;
    if (!hasAnyHistory &&
        active.isEmpty &&
        rewatching.isEmpty &&
        stale.isEmpty &&
        notStarted.isEmpty) {
      return ScrollableCenter(
        child: Text(
          context.tr('series.allCaughtUp'),
          style: TextStyle(color: context.colorTextSecondary),
        ),
      );
    }

    return AnimatedViewSwitcher(
      child: widget.viewMode == _ViewMode.list
          ? _buildListView(context, active, rewatching, notStarted, stale)
          : _buildGridView(context, active, rewatching, notStarted, stale),
    );
  }

  Widget _buildListView(
    BuildContext context,
    List<_ShowEpisodesData> active,
    List<_ShowEpisodesData> rewatching,
    List<_ShowEpisodesData> notStarted,
    List<_ShowEpisodesData> stale,
  ) {
    final skeleton = _historySkeleton();
    final hasAnyHistory = skeleton.isNotEmpty;
    final hasMoreHistory = _historyVisibleCount < skeleton.length;
    final history = _historyExpanded
        ? _resolvedHistoryEntries()
        : const <_HistoryEntry>[];
    return ListView(
      key: const ValueKey('list_view'),
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      children: [
        if (hasAnyHistory) _historyToggleRow(context),
        if (_historyExpanded && _historyLoadingMore) _historyLoaderRow(),
        if (_historyExpanded && !_historyLoadingMore && hasMoreHistory)
          _historyLoadMoreRow(context),
        if (history.isNotEmpty) ..._historyEntryWidgets(context, history),
        if (active.isNotEmpty) ..._activeSection(context, active),
        if (rewatching.isNotEmpty) ..._rewatchSection(context, rewatching),
        // Stale before not-started: a show you already began and dropped is
        // a more likely next pick than one you never opened.
        if (stale.isNotEmpty) ..._staleSection(context, stale),
        if (notStarted.isNotEmpty) ..._notStartedSection(context, notStarted),
        if (_hasMoreItems) _loadMoreRow(context),
      ],
    );
  }

  Widget _historyToggleRow(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        final expanding = !_historyExpanded;
        setState(() => _historyExpanded = expanding);
        if (expanding && _historyVisibleCount == 0) _loadMoreHistory();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              context.tr(
                _historyExpanded ? 'series.watchHistory' : 'series.showHistory',
              ),
              style: TextStyle(
                color: context.colorTextSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            Icon(
              _historyExpanded ? Icons.expand_less : Icons.expand_more,
              color: context.colorTextSecondary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _historyLoadMoreRow(BuildContext context) {
    return Center(
      child: TextButton(
        onPressed: _loadMoreHistory,
        child: Text(context.tr('common.loadMore')),
      ),
    );
  }

  Widget _historyLoaderRow() => const Padding(
    padding: EdgeInsets.symmetric(vertical: 16),
    child: Center(
      child: SizedBox(
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );

  Widget _buildGridView(
    BuildContext context,
    List<_ShowEpisodesData> active,
    List<_ShowEpisodesData> rewatching,
    List<_ShowEpisodesData> notStarted,
    List<_ShowEpisodesData> stale,
  ) {
    return ListView(
      key: const ValueKey('grid_view'),
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      children: [
        if (active.isNotEmpty)
          _buildCardSection(context, context.tr('series.toWatch'), active),
        if (rewatching.isNotEmpty)
          _buildCardSection(
            context,
            context.tr('rewatch.section'),
            rewatching,
            rewatch: true,
          ),
        // Same order as the list view: stale before never-started.
        if (stale.isNotEmpty)
          _buildCardSection(context, context.tr('series.notWatching'), stale),
        if (notStarted.isNotEmpty)
          _buildCardSection(
            context,
            context.tr('series.notStarted'),
            notStarted,
          ),
        if (_hasMoreItems) _loadMoreRow(context),
      ],
    );
  }

  Widget _buildCardSection(
    BuildContext context,
    String label,
    List<_ShowEpisodesData> rows, {
    bool rewatch = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(label),
        SizedBox(
          height: (rows.length / 3).ceil() * 180 + 4,
          child: GridView.builder(
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.67,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
            ),
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final d = rows[index];
              final info = rewatch
                  ? _ProgressInfo(d.rewatchRatio, context.colorAccent)
                  : _progressInfo(context, d);
              return FadeInEntry(
                index: index,
                child: _SeriesProgressCard(
                  // A show can be in two sections at once (new episode out
                  // during a rewatch): only one of them may own the Hero.
                  heroTag: rewatch && d.showsNextEpisode
                      ? null
                      : posterHeroTag('tv', d.item.tmdbId),
                  posterPath: d.posterPath,
                  progress: info?.ratio,
                  barColor: info?.color,
                  onTap: () => Navigator.of(context).push(
                    appRoute(
                      builder: (_) => ShowDetailScreen(libraryItem: d.item),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _sectionHeader(String label) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
    child: Text(
      label,
      style: TextStyle(
        color: context.colorTextSecondary,
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    ),
  );

  void _openEpisodeSheet(
    BuildContext context,
    _ShowEpisodesData d,
    EpisodeRef ep,
  ) {
    final initialIndex = d.allEpisodes.indexWhere((e) => e.key == ep.key);
    showEpisodeDetailSheet(
      context,
      episodes: d.allEpisodes,
      initialIndex: initialIndex < 0 ? 0 : initialIndex,
      watchedMap: d.item.watchedEpisodes,
      onToggleWatched: (episode, newValue) => _toggleEpisode(
        context,
        d.item,
        episode.seasonNumber,
        episode.episodeNumber,
        newValue,
      ),
    );
  }

  void _openRewatchSheet(
    BuildContext context,
    _ShowEpisodesData d,
    EpisodeRef ep,
  ) {
    final run = d.item.rewatch!;
    final episodes = d.allEpisodes.where((e) => run.covers(e.key)).toList();
    final initialIndex = episodes.indexWhere((e) => e.key == ep.key);
    showEpisodeDetailSheet(
      context,
      episodes: episodes,
      initialIndex: initialIndex < 0 ? 0 : initialIndex,
      watchedMap: {for (final e in episodes) e.key: run.isDone(e.key)},
      onToggleWatched: (episode, newValue) => _setRewatched(context, d, episode, newValue),
    );
  }

  List<Widget> _historyEntryWidgets(
    BuildContext context,
    List<_HistoryEntry> entries,
  ) {
    return [
      ...entries.map((h) {
        final ep = h.episode;
        final d = h.show;
        return Opacity(
          opacity: 0.6,
          child: _EpisodeCard(
            posterPath: d.posterPath,
            showTitle: d.showTitle,
            seasonNumber: ep.seasonNumber,
            episodeNumber: ep.episodeNumber,
            episodeTitle: ep.name,
            watched: true,
            dimmed: true,
            badgeLabels: (d.item.episodeRewatchCounts[ep.key] ?? 0) > 0
                ? [context.tr('badge.rewatched')]
                : const [],
            // Unticking an episode of the current rewatch undoes the
            // rewatch, not the first viewing.
            onToggleWatched: () => (d.item.rewatch?.isDone(ep.key) ?? false)
                ? _setRewatched(context, d, ep, false)
                : _toggleEpisode(
                    context,
                    d.item,
                    ep.seasonNumber,
                    ep.episodeNumber,
                    false,
                  ),
            onTapShow: () => Navigator.of(context).push(
              appRoute(builder: (_) => ShowDetailScreen(libraryItem: d.item)),
            ),
            onTapCard: () => _openEpisodeSheet(context, d, ep),
          ),
        );
      }),
    ];
  }

  List<Widget> _activeSection(
    BuildContext context,
    List<_ShowEpisodesData> rows,
  ) {
    return [
      _sectionHeader(context.tr('series.toWatch')),
      for (var i = 0; i < rows.length; i++)
        _buildNextCard(
          context,
          rows[i],
          showMostRecentBadge: i == 0 && rows[i].nextEpisode!.airDate != null,
        ),
    ];
  }

  List<Widget> _rewatchSection(
    BuildContext context,
    List<_ShowEpisodesData> rows,
  ) {
    return [
      _sectionHeader(context.tr('rewatch.section')),
      for (final d in rows)
        _EpisodeCard(
          posterPath: d.posterPath,
          showTitle: d.showTitle,
          seasonNumber: d.nextRewatch!.seasonNumber,
          episodeNumber: d.nextRewatch!.episodeNumber,
          episodeTitle: d.nextRewatch!.name,
          watched: false,
          badgeLabels: [
            rewatchTitle(context, d.item.rewatch!, fullRewatches(d.item)).toUpperCase(),
          ],
          progress: d.rewatchRatio,
          progressLabel: d.rewatchCount,
          onToggleWatched: () => _setRewatched(context, d, d.nextRewatch!, true),
          onTapShow: () => Navigator.of(context).push(
            appRoute(builder: (_) => ShowDetailScreen(libraryItem: d.item)),
          ),
          onTapCard: () => _openRewatchSheet(context, d, d.nextRewatch!),
        ),
    ];
  }

  List<Widget> _staleSection(
    BuildContext context,
    List<_ShowEpisodesData> rows,
  ) {
    return [
      _sectionHeader(context.tr('series.notWatching')),
      for (final d in rows)
        _buildNextCard(context, d, showMostRecentBadge: false),
    ];
  }

  List<Widget> _notStartedSection(
    BuildContext context,
    List<_ShowEpisodesData> rows,
  ) {
    return [
      _sectionHeader(context.tr('series.notStarted')),
      for (final d in rows) _buildNotStartedCard(context, d),
    ];
  }

  Widget _buildNextCard(
    BuildContext context,
    _ShowEpisodesData d, {
    required bool showMostRecentBadge,
  }) {
    final ep = d.nextEpisode!;
    return _EpisodeCard(
      posterPath: d.posterPath,
      showTitle: d.showTitle,
      seasonNumber: ep.seasonNumber,
      episodeNumber: ep.episodeNumber,
      episodeTitle: ep.name,
      extraCount: d.extraUnwatched > 0 ? d.extraUnwatched : null,
      watched: false,
      badgeLabels: showMostRecentBadge
          ? [context.tr('badge.mostRecent')]
          : const [],
      onToggleWatched: () => _toggleEpisode(
        context,
        d.item,
        ep.seasonNumber,
        ep.episodeNumber,
        true,
      ),
      onTapShow: () => Navigator.of(
        context,
      ).push(appRoute(builder: (_) => ShowDetailScreen(libraryItem: d.item))),
      onTapCard: () => _openEpisodeSheet(context, d, ep),
    );
  }

  Widget _buildNotStartedCard(BuildContext context, _ShowEpisodesData d) {
    return Container(
      decoration: BoxDecoration(
        color: context.colorSurface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.colorSurfaceVariant, width: 1),
      ),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            // No poster: a placeholder, not a request for an empty URL.
            child: d.posterPath == null
                ? Container(width: 48, height: 72, color: context.colorSurfaceVariant)
                : CachedNetworkImage(
                    imageUrl: '${TmdbConfig.imageBaseUrlSmall}${d.posterPath}',
                    width: 48,
                    height: 72,
                    fit: BoxFit.cover,
                    errorWidget: (context, url, error) => Container(
                      width: 48,
                      height: 72,
                      color: context.colorSurfaceVariant,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  d.showTitle,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '${d.totalEpisodeCount} ${context.tr(d.totalEpisodeCount > 1 ? 'count.episodes' : 'count.episode')}',
                  style: TextStyle(
                    color: context.colorTextSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.play_arrow, size: 24, color: context.colorAccent),
            onPressed: () => Navigator.of(context).push(
              appRoute(builder: (_) => ShowDetailScreen(libraryItem: d.item)),
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }
}

class _UpcomingTab extends StatefulWidget {
  final List<LibraryItem> tvItems;
  final bool isLoaded;
  final TmdbService tmdb;
  final Future<_CalendarRow?> Function(TmdbService, LibraryItem, bool localOnly) resolveRow;
  final _ViewMode viewMode;
  final VoidCallback onToggleViewMode;

  const _UpcomingTab({
    required this.tvItems,
    required this.isLoaded,
    required this.tmdb,
    required this.resolveRow,
    required this.viewMode,
    required this.onToggleViewMode,
  });

  @override
  State<_UpcomingTab> createState() => _UpcomingTabState();
}

class _UpcomingTabState extends State<_UpcomingTab> {
  static const _pageSize = 20;

  final Map<int, _CalendarRow> _resolved = {};
  bool _showContent = false;
  int _visibleCount = _pageSize;
  final _scrollController = ScrollController();

  List<LibraryItem>? _sortedCache;
  List<LibraryItem>? _sortedCacheSource;

  // Re-sorted on every build, and build runs on every scroll-driven
  // setState. Cached against the item list's identity, which is what
  // changes when the library provider emits.
  List<LibraryItem> _sortedItems() {
    if (_sortedCache != null && identical(_sortedCacheSource, widget.tvItems)) {
      return _sortedCache!;
    }
    final sorted = widget.tvItems.toList();
    sorted.sort(
      (a, b) => (b.lastActivityAt ?? b.addedAt).compareTo(
        a.lastActivityAt ?? a.addedAt,
      ),
    );
    _sortedCacheSource = widget.tvItems;
    return _sortedCache = sorted;
  }

  bool _hasResolvedInitial = false;

  @override
  void initState() {
    super.initState();
    widget.tmdb.revision.addListener(_onTmdbRevision);
    _maybeResolveInitial();
  }

  void _maybeResolveInitial() {
    if (_hasResolvedInitial || !widget.isLoaded) return;
    _hasResolvedInitial = true;
    _resolveAll(isInitial: true);
  }

  @override
  void didUpdateWidget(covariant _UpcomingTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_hasResolvedInitial) {
      _maybeResolveInitial();
      return;
    }
    if (!identical(oldWidget.tvItems, widget.tvItems)) {
      _resolveAll(isInitial: false);
    }
  }

  void _onTmdbRevision() {
    if (_hasResolvedInitial && mounted) _resolveAll(isInitial: false);
  }

  @override
  void dispose() {
    widget.tmdb.revision.removeListener(_onTmdbRevision);
    _scrollController.dispose();
    super.dispose();
  }

  // Every followed show, not just the 20 most recently active ones: an
  // upcoming episode of a show you haven't touched in a while used to stay
  // hidden behind "load more". Show details are already loaded by the
  // profile, so this is mostly memory reads.
  Future<void> _resolveAll({required bool isInitial}) {
    final allIds = widget.tvItems.map((i) => i.tmdbId).toSet();
    _resolved.removeWhere((k, _) => !allIds.contains(k));

    final load = loadTitles<LibraryItem, _CalendarRow?>(
      items: _sortedItems(),
      resolve: (item, localOnly) => widget.resolveRow(widget.tmdb, item, localOnly),
      onResult: (item, row) {
        if (row != null) {
          _resolved[item.tmdbId] = row;
        } else {
          _resolved.remove(item.tmdbId);
        }
      },
      onFailure: (_) {},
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

  // Pages over the upcoming episodes themselves now that every show is
  // resolved up front.
  bool get _hasMoreItems => _visibleCount < _resolved.length;

  void _growVisibleCount() {
    if (!_hasMoreItems) return;
    setState(() => _visibleCount += _pageSize);
  }

  Widget _loadMoreRow(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Center(
        child: OutlinedButton(
          onPressed: _growVisibleCount,
          child: Text(context.tr('common.loadMore')),
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    widget.tmdb.clearCache();
    await _resolveAll(isInitial: false);
  }

  Widget _buildGroupHeader(
    BuildContext context,
    String label,
    DateTime? date,
    int count,
    DateTime now,
  ) {
    String timeLabel = '';
    Color? accentColor;

    if (date != null) {
      final diff = daysUntil(date);
      if (diff <= 1) {
        timeLabel = diff == 0
            ? context.tr('day.today')
            : context.tr('day.tomorrow');
        accentColor = context.colorSoon;
      } else if (diff > 1 && diff <= 7) {
        timeLabel = context.tr('timespan.thisWeek');
        accentColor = context.colorAccentText;
      } else if (diff > 7 && diff <= 30) {
        final weeks = (diff / 7).ceil();
        timeLabel = weeks == 1
            ? context.tr('timespan.nextWeek')
            : context.tr('timespan.nextWeeks');
        accentColor = context.colorLater;
      }
    }
    // "Demain" under a group already titled "Demain" said it twice.
    if (timeLabel.toLowerCase() == label.toLowerCase()) timeLabel = '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.colorTextPrimary,
                  ),
                ),
                if (timeLabel.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      timeLabel,
                      style: TextStyle(
                        fontSize: 12,
                        color: accentColor ?? context.colorTextSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            decoration: BoxDecoration(
              color: context.colorSurfaceVariant,
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Text(
              '$count ${context.tr(count > 1 ? 'count.episodes' : 'count.episode')}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: context.colorTextSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleEpisode(
    BuildContext context,
    LibraryItem item,
    int season,
    int episode,
    bool newValue,
  ) {
    if (!newValue) AppSounds.play(context, Sfx.uncheck);
    final uid = context.read<AuthProvider>().user!.uid;
    return context.read<LibraryService>().markEpisodeWatched(
      uid: uid,
      tmdbId: item.tmdbId,
      season: season,
      episode: episode,
      watched: newValue,
    );
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    context.watch<SettingsProvider>();
    if (!widget.isLoaded) {
      return const PosterGridSkeleton(childAspectRatio: 0.67);
    }
    if (widget.tvItems.isEmpty) {
      return ScrollableCenter(
        child: Text(
          context.tr('series.trackShow'),
          style: TextStyle(color: context.colorTextSecondary),
        ),
      );
    }
    if (!_showContent) {
      return const PosterGridSkeleton(childAspectRatio: 0.67);
    }
    final sortedRows =
        _sortedItems()
            .map((i) => _resolved[i.tmdbId])
            .whereType<_CalendarRow>()
            .toList()
          ..sort((a, b) {
            final aDate = a.episode.airDate;
            final bDate = b.episode.airDate;
            if (aDate == null && bDate == null) return 0;
            if (aDate == null) return 1;
            if (bDate == null) return -1;
            return aDate.compareTo(bDate);
          });
    final rows = sortedRows.take(_visibleCount).toList();
    if (rows.isEmpty) {
      return ScrollableCenter(
        child: Text(
          context.tr('series.upcomingEmpty'),
          style: TextStyle(color: context.colorTextSecondary),
        ),
      );
    }

    final now = DateTime.now();
    final groups = <String, List<_CalendarRow>>{};
    final groupDates = <String, DateTime?>{};
    for (final row in rows) {
      final date = row.episode.airDate;
      final label = date != null
          ? _dayGroupLabel(context, date)
          : context.tr('day.unknown');
      groups.putIfAbsent(label, () => []).add(row);
      if (!groupDates.containsKey(label)) groupDates[label] = date;
    }

    final children = <Widget>[];
    groups.forEach((label, groupRows) {
      final date = groupDates[label];
      children.add(
        _buildGroupHeader(context, label, date, groupRows.length, now),
      );
      if (widget.viewMode == _ViewMode.list) {
        for (final row in groupRows) {
          final date = row.episode.airDate;
          final badges = <String>[context.tr('badge.new')];
          if (row.episode.episodeNumber == 1)
            badges.add(context.tr('badge.premiere'));
          final aired = date != null && date.isBefore(now);
          if (aired) badges.add(context.tr('badge.aired'));
          final watched = row.item.watchedEpisodes[row.episode.key] ?? false;
          children.add(
            _EpisodeCard(
              posterPath: row.posterPath,
              showTitle: row.showTitle,
              seasonNumber: row.episode.seasonNumber,
              episodeNumber: row.episode.episodeNumber,
              episodeTitle: row.episode.name,
              badgeLabels: badges,
              watched: watched,
              onToggleWatched: () => _toggleEpisode(
                context,
                row.item,
                row.episode.seasonNumber,
                row.episode.episodeNumber,
                !watched,
              ),
              onTapShow: () => Navigator.of(context).push(
                appRoute(
                  builder: (_) => ShowDetailScreen(libraryItem: row.item),
                ),
              ),
              onTapCard: () => showEpisodeDetailSheet(
                context,
                episodes: [
                  EpisodeRef(
                    seasonNumber: row.episode.seasonNumber,
                    episodeNumber: row.episode.episodeNumber,
                    name: row.episode.name,
                    airDate: row.episode.airDate,
                    overview: '',
                    stillPath: row.posterPath,
                  ),
                ],
                initialIndex: 0,
                watchedMap: row.item.watchedEpisodes,
                onToggleWatched: (episode, newValue) => _toggleEpisode(
                  context,
                  row.item,
                  episode.seasonNumber,
                  episode.episodeNumber,
                  newValue,
                ),
              ),
            ),
          );
        }
      } else {
        children.add(
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              childAspectRatio: 0.67,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
            ),
            itemCount: groupRows.length,
            itemBuilder: (context, index) {
              final row = groupRows[index];
              final date = row.episode.airDate;
              return FadeInEntry(
                index: index,
                child: _SeriesProgressCard(
                  // No heroTag: a show can appear in both tabs at once, and
                  // only one may claim the tag (duplicate-Hero error otherwise).
                  posterPath: row.posterPath,
                  daysUntil: date != null ? daysUntil(date) : null,
                  onTap: () => Navigator.of(context).push(
                    appRoute(
                      builder: (_) => ShowDetailScreen(libraryItem: row.item),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      }
    });

    if (_hasMoreItems) children.add(_loadMoreRow(context));

    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      children: children,
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  final String? posterPath;
  final String showTitle;
  final int seasonNumber;
  final int episodeNumber;
  final String episodeTitle;
  final int? extraCount;
  final List<String> badgeLabels;
  final bool watched;
  final bool dimmed;
  // Rewatch progress, drawn next to the badge.
  final double? progress;
  final String? progressLabel;
  final VoidCallback onToggleWatched;
  final VoidCallback onTapShow;
  final VoidCallback? onTapCard;

  const _EpisodeCard({
    required this.posterPath,
    required this.showTitle,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.episodeTitle,
    this.extraCount,
    this.badgeLabels = const [],
    required this.watched,
    this.dimmed = false,
    this.progress,
    this.progressLabel,
    required this.onToggleWatched,
    required this.onTapShow,
    this.onTapCard,
  });

  Widget _buildBadge(BuildContext context, String label) {
    context.watch<SettingsProvider>();
    Color? fill;
    // Unfilled badges sit directly on the card surface, so they follow the
    // theme; the filled ones carry their own background and keep fixed
    // contrast colors (black on accent, white on green).
    var textColor = context.colorTextPrimary;
    final newLabel = context.tr('badge.new');
    final airedLabel = context.tr('badge.aired');

    if (label == newLabel) {
      fill = context.colorAccent;
      textColor = Colors.black;
    } else if (label == airedLabel) {
      fill = Colors.green;
      textColor = Colors.white;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fill,
        border: fill == null ? Border.all(color: context.colorTextSecondary) : null,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titleColor = dimmed ? context.colorTextSecondary : context.colorTextPrimary;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTapCard,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: context.colorSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 70,
                height: 100,
                child: posterPath != null
                    ? CachedNetworkImage(
                        imageUrl: '${TmdbConfig.imageBaseUrlTiny}$posterPath',
                        fit: BoxFit.cover,
                        fadeInDuration: const Duration(milliseconds: 150),
                        placeholder: (_, __) =>
                            Container(color: context.colorSurfaceVariant),
                        errorWidget: (_, __, ___) => Container(
                          color: context.colorSurfaceVariant,
                          child: Icon(
                            Icons.tv,
                            color: context.colorTextSecondary,
                          ),
                        ),
                      )
                    : Container(
                        color: context.colorSurfaceVariant,
                        child: Icon(
                          Icons.tv,
                          color: context.colorTextSecondary,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  GestureDetector(
                    onTap: onTapShow,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(color: context.colorTextSecondary),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              showTitle.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(Icons.chevron_right, size: 14),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Text(
                        'S${seasonNumber.toString().padLeft(2, '0')} | E${episodeNumber.toString().padLeft(2, '0')}',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: titleColor,
                        ),
                      ),
                      if (extraCount != null && extraCount! > 0)
                        Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(
                            '+$extraCount',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: context.colorTextSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    episodeTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: titleColor),
                  ),
                  if (progress != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final label in badgeLabels) _buildBadge(context, label),
                        if (progressLabel != null)
                          Text(
                            progressLabel!,
                            style: TextStyle(
                              color: context.colorTextSecondary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: AnimatedProgressBar(
                        value: progress!,
                        color: context.colorAccent,
                        backgroundColor: context.colorSurfaceVariant,
                      ),
                    ),
                  ]
                  else if (badgeLabels.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: badgeLabels
                            .map((label) => _buildBadge(context, label))
                            .toList(),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            RoundCheck(checked: watched, onTap: onToggleWatched),
          ],
        ),
      ),
    );
  }
}

class _SeriesProgressCard extends StatelessWidget {
  // Nullable so only one of the two tabs claims the Hero tag for a show
  // that's in both (see _buildGridView above).
  final String? heroTag;
  final String? posterPath;
  final VoidCallback onTap;
  final double? progress;
  final Color? barColor;
  final int? daysUntil;

  const _SeriesProgressCard({
    this.heroTag,
    required this.posterPath,
    required this.onTap,
    this.progress,
    this.barColor,
    this.daysUntil,
  });

  Widget? _buildDayBadge(BuildContext context) {
    final days = daysUntil;
    if (days == null || days == 0) return null;
    if (days < 0) {
      return Text(
        context.tr('day.yesterday'),
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w800,
          fontSize: 13,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$days',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 20,
            height: 1,
          ),
        ),
        Text(
          days == 1 ? context.tr('time.day') : context.tr('time.days'),
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 9,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dayBadge = _buildDayBadge(context);
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: _posterImage(context, heroTag),
          ),
          if (dayBadge != null)
            Positioned(
              left: 6,
              bottom: progress != null ? 12 : 6,
              child: dayBadge,
            ),
          if (progress != null && barColor != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                height: 6,
                color: Colors.black45,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: progress!.clamp(0.0, 1.0).toDouble(),
                  child: Container(color: barColor),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _posterImage(BuildContext context, String? heroTag) {
    final image = posterPath != null
        ? CachedNetworkImage(
            imageUrl: '${TmdbConfig.imageBaseUrlSmall}$posterPath',
            fit: BoxFit.cover,
            fadeInDuration: const Duration(milliseconds: 200),
            placeholder: (_, __) => Container(color: context.colorSurfaceVariant),
            errorWidget: (_, __, ___) => Container(
              color: context.colorSurfaceVariant,
              child: Icon(Icons.tv, color: context.colorTextSecondary),
            ),
          )
        : Container(
            color: context.colorSurfaceVariant,
            child: Icon(Icons.tv, color: context.colorTextSecondary),
          );
    return heroTag != null ? Hero(tag: heroTag, child: image) : image;
  }
}
