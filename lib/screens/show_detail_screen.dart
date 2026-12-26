import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../config/tmdb_config.dart';
import '../config/constants.dart';
import '../l10n/localization_context.dart';
import '../utils/concurrency.dart';
import '../logic/rewatch.dart';
import '../logic/up_next.dart';
import '../models/library_item.dart';
import '../models/rewatch_run.dart';
import '../models/tmdb_models.dart';
import '../providers/auth_provider.dart';
import '../providers/library_provider.dart';
import '../providers/settings_provider.dart';
import '../services/library_service.dart';
import '../services/notification_service.dart';
import '../services/tmdb_service.dart';
import '../sound/app_sounds.dart';
import '../theme/app_theme.dart';
import '../widgets/add_bar.dart';
import '../widgets/add_to_list_sheet.dart';
import '../widgets/animations.dart';
import '../widgets/animated_progress_bar.dart';
import '../widgets/app_page_route.dart';
import '../widgets/completion_celebration.dart';
import '../widgets/image_gallery.dart';
import '../widgets/media_info_sections.dart';
import '../widgets/episode_detail_sheet.dart';
import '../widgets/poster_hero_tag.dart';
import '../widgets/rewatch_widgets.dart';
import '../widgets/round_check.dart';
import '../widgets/skeletons.dart';
import 'movie_detail_screen.dart';

enum _GapPromptChoice { yes, no, never }

enum _RewatchChoice { notWatched, rewatch, watchedOnce }

class ShowDetailScreen extends StatefulWidget {
  final LibraryItem? libraryItem;
  final int? previewTmdbId;

  const ShowDetailScreen({super.key, required LibraryItem libraryItem})
      : libraryItem = libraryItem,
        previewTmdbId = null;

  /// Shows a series' details without adding it to the library. Use when the
  /// user is just browsing (e.g. Explorer, recommendations) — following only
  /// happens when they tap "Suivre" or an action that requires it (marking
  /// an episode watched, favoriting, etc).
  const ShowDetailScreen.preview({super.key, required int tmdbId})
      : libraryItem = null,
        previewTmdbId = tmdbId;

  int get tmdbId => libraryItem?.tmdbId ?? previewTmdbId!;

  @override
  State<ShowDetailScreen> createState() => _ShowDetailScreenState();
}

class _ShowDetailScreenState extends State<ShowDetailScreen> with TickerProviderStateMixin {
  LibraryItem? _libraryItem;
  TvDetails? _details;
  bool _loadError = false;
  Map<int, SeasonDetails> _seasonsByNumber = {};
  Set<int> _expandedSeasons = {};
  Map<String, bool> _watchedEpisodes = {};
  Map<String, int> _rewatchCounts = {};
  RewatchRun? _rewatch;
  int _completedRewatches = 0;
  bool _favorite = false;
  bool _notificationsEnabled = false;
  late TabController _tabController;
  late final AnimationController _celebrationController = AnimationController(
    vsync: this,
    duration: AppConstants.celebrationDuration,
  );

  // Fetched once and reused across rebuilds — building these inline inside
  // _buildAboutTab would re-hit TMDB on every setState in this screen (e.g.
  // every episode checkbox tap), since TabBarView builds both tabs eagerly.
  late Future<List<WatchProvider>> _watchProvidersFuture;
  late Future<List<CastMember>> _creditsFuture;
  late Future<List<SimilarMedia>> _similarFuture;
  late Future<TitleImages> _imagesFuture;

  @override
  void initState() {
    super.initState();
    _libraryItem = widget.libraryItem;
    _watchedEpisodes = Map.of(widget.libraryItem?.watchedEpisodes ?? {});
    _rewatchCounts = Map.of(widget.libraryItem?.episodeRewatchCounts ?? {});
    _rewatch = widget.libraryItem?.rewatch;
    _completedRewatches = widget.libraryItem?.completedRewatches ?? 0;
    _favorite = widget.libraryItem?.favorite ?? false;
    _notificationsEnabled = widget.libraryItem?.notificationsEnabled ?? false;
    _tabController = TabController(length: 2, vsync: this);
    final tmdb = context.read<TmdbService>();
    _watchProvidersFuture = tmdb.getTvWatchProviders(widget.tmdbId);
    _creditsFuture = tmdb.getTvCredits(widget.tmdbId);
    _similarFuture = tmdb.getSimilarTv(widget.tmdbId);
    _imagesFuture = tmdb.getTvImages(widget.tmdbId);
    _load();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _removeCelebration();
    _celebrationController.dispose();
    super.dispose();
  }

  void _showSaveError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Échec de la sauvegarde. Réessaie.')),
    );
  }

  Future<LibraryItem?> _ensureFollowed() async {
    final current = _libraryItem;
    if (current != null) return current;
    final uid = context.read<AuthProvider>().user!.uid;
    try {
      final item = await context.read<LibraryService>().addToLibrary(
            uid: uid,
            tmdbId: widget.tmdbId,
            type: 'tv',
          );
      if (mounted) setState(() => _libraryItem = item);
      return item;
    } catch (_) {
      _showSaveError();
      return null;
    }
  }

  Future<void> _follow() async {
    AppSounds.play(context, Sfx.add);
    await _ensureFollowed();
  }

  Future<void> _toggleFavorite() async {
    // Flip instantly, even if not followed yet — same fix as the watched
    // checkmarks: awaiting _ensureFollowed() first meant favoriting a
    // preview show waited on a full addToLibrary round-trip before the
    // heart visually changed at all.
    final newValue = !_favorite;
    final previous = _favorite;
    setState(() => _favorite = newValue);
    if (newValue) AppSounds.play(context, Sfx.favorite);
    final item = await _ensureFollowed();
    if (item == null) {
      if (mounted) setState(() => _favorite = previous);
      return;
    }
    final uid = context.read<AuthProvider>().user!.uid;
    try {
      await context.read<LibraryService>().toggleFavorite(
            uid: uid,
            tmdbId: item.tmdbId,
            type: 'tv',
            favorite: newValue,
          );
    } catch (_) {
      if (mounted) setState(() => _favorite = previous);
      _showSaveError();
    }
  }

  Future<void> _unfollow() async {
    final item = _libraryItem;
    if (item == null) return;
    final uid = context.read<AuthProvider>().user!.uid;
    try {
      await context.read<LibraryService>().removeFromLibrary(
            uid: uid,
            tmdbId: item.tmdbId,
            type: 'tv',
          );
      await NotificationService.instance.cancelShowReminder(item.tmdbId);
      if (mounted) Navigator.of(context).maybePop();
    } catch (_) {
      _showSaveError();
    }
  }

  Future<void> _syncNotification() async {
    final item = _libraryItem;
    final details = _details;
    if (item == null || details == null || !_notificationsEnabled || !mounted) return;
    if (!context.read<SettingsProvider>().enableNotifications) return;
    // The next episode to *air*. This used the next unwatched episode, which
    // by definition has already aired — so its "evening before" was always
    // in the past and no reminder was ever scheduled.
    final airDate = details.nextEpisodeToAir?.airDate;
    if (airDate == null) {
      await NotificationService.instance.cancelShowReminder(item.tmdbId);
      return;
    }
    await NotificationService.instance.scheduleShowReminder(
      tmdbId: item.tmdbId,
      showName: details.name,
      episodeAirDate: airDate,
    );
  }

  Future<void> _toggleNotifications() async {
    final newValue = !_notificationsEnabled;
    if (newValue) {
      // Turning a bell on is an explicit "remind me": make sure the global
      // switch in Settings isn't silently blocking it.
      final settings = context.read<SettingsProvider>();
      if (!settings.enableNotifications) await settings.setEnableNotifications(true);
      final granted = await NotificationService.instance.requestPermission();
      if (!granted) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Autorise les notifications dans les réglages pour recevoir des rappels.')),
          );
        }
        return;
      }
    }
    setState(() => _notificationsEnabled = newValue);
    final item = await _ensureFollowed();
    if (item == null) {
      if (mounted) setState(() => _notificationsEnabled = !newValue);
      return;
    }
    final uid = context.read<AuthProvider>().user!.uid;
    try {
      await context.read<LibraryService>().setNotificationsEnabled(
            uid: uid,
            tmdbId: item.tmdbId,
            enabled: newValue,
          );
      if (newValue) {
        await _syncNotification();
      } else {
        await NotificationService.instance.cancelShowReminder(item.tmdbId);
      }
    } catch (_) {
      if (mounted) setState(() => _notificationsEnabled = !newValue);
      _showSaveError();
    }
  }

  Future<void> _load() async {
    final tmdb = context.read<TmdbService>();
    setState(() => _loadError = false);
    final TvDetails details;
    try {
      details = await tmdb.getTvDetails(widget.tmdbId);
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
      return;
    }
    if (!mounted) return;
    setState(() => _details = details);

    final seasonNumbers = details.seasons.map((s) => s.seasonNumber).toList();
    final loaded = <int, SeasonDetails>{};
    await forEachBounded(seasonNumbers, 4, (n) async {
      try {
        loaded[n] = await tmdb.getSeasonDetails(widget.tmdbId, n);
      } catch (_) {
        // Leave this season unavailable rather than aborting the rest.
      }
    });
    if (!mounted) return;
    setState(() => _seasonsByNumber = loaded);

    final next = _nextRewatchEpisode ?? _nextEpisode;
    final defaultSeason =
        next?.seasonNumber ?? (details.seasons.isNotEmpty ? details.seasons.first.seasonNumber : null);
    setState(() => _expandedSeasons = defaultSeason != null ? {defaultSeason} : {});
    await _syncNotification();
  }

  Future<void> _refresh() async {
    final tmdb = context.read<TmdbService>();
    tmdb.clearCache();
    setState(() {
      _watchProvidersFuture = tmdb.getTvWatchProviders(widget.tmdbId);
      _creditsFuture = tmdb.getTvCredits(widget.tmdbId);
      _similarFuture = tmdb.getSimilarTv(widget.tmdbId);
      _imagesFuture = tmdb.getTvImages(widget.tmdbId);
    });
    await _load();
  }

  List<EpisodeRef> get _mainEpisodesInOrder {
    final seasons = (_details?.seasons ?? const <SeasonSummary>[]).where((s) => s.seasonNumber >= 1).toList()
      ..sort((a, b) => a.seasonNumber.compareTo(b.seasonNumber));
    final result = <EpisodeRef>[];
    for (final s in seasons) {
      final sd = _seasonsByNumber[s.seasonNumber];
      if (sd != null) result.addAll(sd.episodes);
    }
    return result;
  }

  EpisodeRef? get _nextEpisode => nextUnwatchedEpisode(
        episodesInOrder: _mainEpisodesInOrder,
        watchedEpisodes: _watchedEpisodes,
        now: DateTime.now(),
      );

  EpisodeRef? get _nextRewatchEpisode {
    final run = _rewatch;
    if (run == null) return null;
    final left = remainingRewatch(
      run: run,
      episodesInOrder: _mainEpisodesInOrder,
      watchedEpisodes: _watchedEpisodes,
    );
    return left.isEmpty ? null : left.first;
  }

  int get _fullRewatches => countFullRewatches(
        completed: _completedRewatches,
        watchedEpisodes: _watchedEpisodes,
        counts: _rewatchCounts,
      );

  /// Whether checkmarks on this episode are about the rewatch rather than
  /// the first viewing.
  bool _inRewatch(String key) => (_rewatch?.covers(key) ?? false) && (_watchedEpisodes[key] ?? false);

  bool _isChecked(String key) =>
      _inRewatch(key) ? _rewatch!.isDone(key) : (_watchedEpisodes[key] ?? false);

  Map<String, bool> get _checkedMap => {for (final k in _watchedEpisodes.keys) k: _isChecked(k)};

  int _watchedCountForSeason(int seasonNumber) {
    final prefix = 's${seasonNumber}e';
    return _watchedEpisodes.entries.where((e) => e.value && e.key.startsWith(prefix)).length;
  }

  int get _totalMainEpisodes => (_details?.seasons ?? const <SeasonSummary>[])
      .where((s) => s.seasonNumber >= 1)
      .fold(0, (sum, s) => sum + s.episodeCount);

  int get _totalWatchedMain => (_details?.seasons ?? const <SeasonSummary>[])
      .where((s) => s.seasonNumber >= 1)
      .fold(0, (sum, s) => sum + _watchedCountForSeason(s.seasonNumber));

  bool get _isFullyWatched => _totalMainEpisodes > 0 && _totalWatchedMain >= _totalMainEpisodes;

  OverlayEntry? _celebrationEntry;

  /// Shown through the root overlay rather than this screen's Stack: marking
  /// the last episode often happens from the episode sheet, which is itself
  /// an overlay entry, so an in-tree celebration rendered behind it.
  void _maybeCelebrate() {
    final details = _details;
    if (details == null || !details.isEnded || !_isFullyWatched) return;
    _celebrate();
  }

  void _celebrate({String? label}) {
    _removeCelebration();
    final entry = OverlayEntry(
      builder: (_) => CompletionCelebration(
        controller: _celebrationController,
        posterPath: _details?.posterPath,
        label: label,
      ),
    );
    _celebrationEntry = entry;
    Overlay.of(context, rootOverlay: true).insert(entry);
    HapticFeedback.mediumImpact();
    AppSounds.play(context, Sfx.complete);
    _celebrationController.forward(from: 0).whenComplete(_removeCelebration);
  }

  void _removeCelebration() {
    _celebrationEntry?.remove();
    _celebrationEntry = null;
  }

  // "Vue une fois" only makes sense — and only appears, matching TV Time —
  // once there's an actual rewatch count to reset back down; otherwise it'd
  // be a no-op sitting next to "Pas vue" and "+1 Revue".
  Future<_RewatchChoice?> _askRewatchChoice({required bool showWatchedOnce}) {
    return showDialog<_RewatchChoice>(
      context: context,
      builder: (context) => SimpleDialog(
        backgroundColor: context.colorSurface,
        title: const Text('Marquer comme...'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(_RewatchChoice.notWatched),
            child: Row(children: [
              Icon(Icons.visibility_off_outlined, color: context.colorTextSecondary),
              SizedBox(width: 12),
              Text('Pas vue'),
            ]),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(_RewatchChoice.rewatch),
            child: Row(children: [
              Icon(Icons.replay, color: context.colorAccent),
              const SizedBox(width: 12),
              const Text('+1 Revue'),
            ]),
          ),
          if (showWatchedOnce)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(_RewatchChoice.watchedOnce),
              child: Row(children: [
                Icon(Icons.looks_one_outlined, color: context.colorTextSecondary),
                SizedBox(width: 12),
                Text('Vue une fois'),
              ]),
            ),
        ],
      ),
    );
  }

  /// Dates as the library last had them: this screen only keeps the checks.
  Map<String, DateTime> get _knownWatchedAt {
    for (final i in context.read<LibraryProvider>().items) {
      if (i.type == 'tv' && i.tmdbId == widget.tmdbId) return i.episodeWatchedAt;
    }
    return _libraryItem?.episodeWatchedAt ?? const {};
  }

  bool get _canRewatch => _rewatch == null && _rewatchableSeasons.isNotEmpty;

  List<int> get _rewatchableSeasons {
    final seasons = {
      for (final e in _mainEpisodesInOrder)
        if (_watchedEpisodes[e.key] ?? false) e.seasonNumber,
    };
    return seasons.toList()..sort();
  }

  Future<void> _startRewatch() async {
    final item = _libraryItem;
    final seasons = _rewatchableSeasons;
    if (item == null || seasons.isEmpty) return;
    final resumed = _resumableRewatch(_knownWatchedAt);
    var startSeason = seasons.first;
    if (seasons.length > 1 || resumed != null) {
      final choice = await showRewatchStartSheet(
        context,
        seasons: seasons,
        seasonName: (n) => _details?.seasons.where((s) => s.seasonNumber == n).firstOrNull?.name ?? 'S$n',
        resumeCount: resumed?.done.length,
      );
      if (choice == null || !mounted) return;
      if (choice == rewatchResume) return _saveNewRewatch(resumed!);
      startSeason = choice;
    }
    final run = buildRewatch(
      episodesInOrder: _mainEpisodesInOrder,
      watchedEpisodes: _watchedEpisodes,
      startSeason: startSeason,
      now: DateTime.now(),
    );
    if (run == null) return;
    await _saveNewRewatch(run);
  }

  RewatchRun? _resumableRewatch(Map<String, DateTime> watchedAt, {String? from}) => resumeRewatch(
        episodesInOrder: _mainEpisodesInOrder,
        watchedEpisodes: _watchedEpisodes,
        counts: _rewatchCounts,
        watchedAt: watchedAt,
        completedRewatches: _completedRewatches,
        now: DateTime.now(),
        from: from,
      );

  Future<void> _saveNewRewatch(RewatchRun run) async {
    setState(() {
      _rewatch = run;
      final next = _nextRewatchEpisode;
      if (next != null) _expandedSeasons = {next.seasonNumber};
    });
    _tabController.animateTo(1);
    try {
      await context.read<LibraryService>().startRewatch(
            uid: context.read<AuthProvider>().user!.uid,
            tmdbId: widget.tmdbId,
            run: run,
          );
    } catch (_) {
      if (mounted) setState(() => _rewatch = null);
      _showSaveError();
    }
  }

  Future<void> _stopRewatch() async {
    final run = _rewatch;
    if (run == null) return;
    final confirmed = await showRewatchConfirm(
      context,
      title: context.tr('rewatch.stopTitle'),
      body: context.tr('rewatch.stopBody'),
      confirm: context.tr('rewatch.stop'),
      cancel: context.tr('rewatch.keepGoing'),
    );
    if (!confirmed || !mounted) return;
    setState(() => _rewatch = null);
    try {
      await context.read<LibraryService>().stopRewatch(
            uid: context.read<AuthProvider>().user!.uid,
            tmdbId: widget.tmdbId,
          );
    } catch (_) {
      if (mounted) setState(() => _rewatch = run);
      _showSaveError();
    }
  }

  Future<void> _tickRewatch(List<String> keys) {
    final run = _rewatch!;
    return _applyRewatch(tickRewatch(
      run: run,
      keys: keys,
      episodesInOrder: _mainEpisodesInOrder,
      watchedEpisodes: _watchedEpisodes,
      counts: _rewatchCounts,
      watchedAt: _knownWatchedAt,
      completedRewatches: _completedRewatches,
      now: DateTime.now(),
    ));
  }

  Future<void> _untickRewatch(List<String> keys) {
    AppSounds.play(context, Sfx.uncheck);
    return _applyRewatch(untickRewatch(run: _rewatch!, keys: keys, counts: _rewatchCounts));
  }

  Future<void> _applyRewatch(RewatchChange change) async {
    final previousRun = _rewatch;
    final previousCompleted = _completedRewatches;
    final previousCounts = {for (final k in change.counts.keys) k: _rewatchCounts[k] ?? 0};
    setState(() {
      _rewatch = change.run;
      _rewatchCounts.addAll(change.counts);
      _completedRewatches = change.completedRewatches ?? _completedRewatches;
    });
    if (change.finished) _celebrate(label: context.tr('rewatch.finished'));
    try {
      await context.read<LibraryService>().applyRewatchChange(
            uid: context.read<AuthProvider>().user!.uid,
            tmdbId: widget.tmdbId,
            change: change,
          );
    } catch (_) {
      if (mounted) {
        setState(() {
          _rewatch = previousRun;
          _rewatchCounts.addAll(previousCounts);
          _completedRewatches = previousCompleted;
        });
      }
      _showSaveError();
    }
  }

  Future<void> _toggleRewatchedEpisode(EpisodeRef ep) async {
    if (_rewatch!.isDone(ep.key)) return _untickRewatch([ep.key]);

    final item = _libraryItem;
    final earlier = [
      for (final e in _seasonsByNumber[ep.seasonNumber]?.episodes ?? const <EpisodeRef>[])
        if (e.episodeNumber < ep.episodeNumber && _inRewatch(e.key) && !_rewatch!.isDone(e.key)) e.key,
    ];
    if (earlier.isNotEmpty && item != null && !item.skipGapPrompt) {
      final choice = await _askMarkPreviousEpisodes(rewatch: true);
      if (!mounted || _rewatch == null) return;
      if (choice == _GapPromptChoice.yes) return _tickRewatch([...earlier, ep.key]);
      if (choice == _GapPromptChoice.never) {
        setState(() => _libraryItem = item.copyWith(skipGapPrompt: true));
        context
            .read<LibraryService>()
            .setSkipGapPrompt(uid: context.read<AuthProvider>().user!.uid, tmdbId: item.tmdbId, skip: true)
            .catchError((Object _) => _showSaveError());
      }
    }
    return _tickRewatch([ep.key]);
  }

  Future<void> _toggleRewatchedSeason(List<String> keys) async {
    final left = keys.where((k) => !_rewatch!.isDone(k)).toList();
    if (left.isNotEmpty) {
      AppSounds.play(context, Sfx.check);
      return _tickRewatch(left);
    }
    final confirmed = await showRewatchConfirm(
      context,
      title: context.tr('rewatch.uncheckSeasonTitle'),
      body: context.tr('rewatch.uncheckSeasonBody'),
      confirm: context.tr('rewatch.uncheck'),
      cancel: context.tr('common.cancel'),
    );
    if (confirmed && mounted && _rewatch != null) await _untickRewatch(keys);
  }

  Future<void> _finishRewatch() async {
    final left = remainingRewatch(
      run: _rewatch!,
      episodesInOrder: _mainEpisodesInOrder,
      watchedEpisodes: _watchedEpisodes,
    );
    final confirmed = await showRewatchConfirm(
      context,
      title: context.tr('rewatch.checkAllTitle'),
      body: context.tr('rewatch.checkAllBody').replaceAll('{n}', '${left.length}'),
      confirm: context.tr('rewatch.checkAll'),
      cancel: context.tr('common.cancel'),
    );
    if (confirmed && mounted && _rewatch != null) await _tickRewatch([for (final e in left) e.key]);
  }

  /// After a "+1 Revue" outside of any tracked rewatch: that's usually the
  /// start of one, so offer to follow it from there, episodes already marked
  /// that way included.
  void _suggestRewatch(List<String> keys, Map<String, DateTime> watchedAtBefore) {
    if (!mounted || _rewatch != null) return;
    final first = _mainEpisodesInOrder.where((e) => keys.contains(e.key)).firstOrNull;
    if (first == null) return;
    final run = _resumableRewatch(watchedAtBefore, from: first.key);
    if (run == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(context.tr('rewatch.suggest')),
        action: SnackBarAction(
          label: context.tr('rewatch.follow'),
          onPressed: () {
            if (mounted && _rewatch == null) _saveNewRewatch(run);
          },
        ),
      ));
  }

  Future<void> _toggleEpisode(EpisodeRef ep) async {
    if (_inRewatch(ep.key)) return _toggleRewatchedEpisode(ep);
    final wasWatched = _watchedEpisodes[ep.key] ?? false;

    if (wasWatched) {
      // Already watched implies already followed (you can't be watched
      // without a library entry), so _ensureFollowed() resolves instantly
      // here — no need for the optimistic-before-follow treatment below.
      final item = await _ensureFollowed();
      if (item == null) return;
      final uid = context.read<AuthProvider>().user!.uid;
      final library = context.read<LibraryService>();

      final choice = await _askRewatchChoice(showWatchedOnce: (_rewatchCounts[ep.key] ?? 0) > 0);
      if (!mounted || choice == null) return;
      if (choice == _RewatchChoice.rewatch) {
        AppSounds.play(context, Sfx.check);
        final previousCount = _rewatchCounts[ep.key] ?? 0;
        final watchedAtBefore = Map.of(_knownWatchedAt);
        setState(() => _rewatchCounts[ep.key] = previousCount + 1);
        _suggestRewatch([ep.key], watchedAtBefore);
        try {
          await library.incrementRewatch(uid: uid, tmdbId: item.tmdbId, episodeKeys: [ep.key]);
        } catch (_) {
          if (mounted) setState(() => _rewatchCounts[ep.key] = previousCount);
          _showSaveError();
        }
        return;
      }
      if (choice == _RewatchChoice.watchedOnce) {
        final previousCount = _rewatchCounts[ep.key] ?? 0;
        setState(() => _rewatchCounts[ep.key] = 0);
        try {
          await library.resetRewatch(uid: uid, tmdbId: item.tmdbId, episodeKeys: [ep.key]);
        } catch (_) {
          if (mounted) setState(() => _rewatchCounts[ep.key] = previousCount);
          _showSaveError();
        }
        return;
      }
      AppSounds.play(context, Sfx.uncheck);
      setState(() => _watchedEpisodes[ep.key] = false);
      try {
        await library.markEpisodeWatched(
          uid: uid,
          tmdbId: item.tmdbId,
          season: ep.seasonNumber,
          episode: ep.episodeNumber,
          watched: false,
        );
      } catch (_) {
        if (mounted) setState(() => _watchedEpisodes[ep.key] = true);
        _showSaveError();
      }
      return;
    }

    // Not yet watched: check the box instantly, even if the show isn't
    // followed yet — otherwise a first tap on a preview show waits through
    // a full addToLibrary round-trip before anything visibly happens.
    setState(() => _watchedEpisodes[ep.key] = true);
    final item = await _ensureFollowed();
    if (item == null) {
      if (mounted) setState(() => _watchedEpisodes[ep.key] = false);
      return;
    }
    final uid = context.read<AuthProvider>().user!.uid;
    final library = context.read<LibraryService>();

    if (!item.skipGapPrompt) {
      final season = _seasonsByNumber[ep.seasonNumber];
      if (season != null) {
        final earlierUnwatched = season.episodes
            .where((e) => e.episodeNumber < ep.episodeNumber && !(_watchedEpisodes[e.key] ?? false))
            .toList();
        if (earlierUnwatched.isNotEmpty) {
          final choice = await _askMarkPreviousEpisodes();
          if (!mounted) return;
          if (choice == _GapPromptChoice.never) {
            try {
              await library.setSkipGapPrompt(uid: uid, tmdbId: item.tmdbId, skip: true);
              if (mounted) setState(() => _libraryItem = item.copyWith(skipGapPrompt: true));
            } catch (_) {
              _showSaveError();
            }
          } else if (choice == _GapPromptChoice.yes) {
            setState(() {
              for (final e in earlierUnwatched) {
                _watchedEpisodes[e.key] = true;
              }
              _watchedEpisodes[ep.key] = true;
            });
            try {
              await library.markSeasonWatched(
                uid: uid,
                tmdbId: item.tmdbId,
                season: ep.seasonNumber,
                episodeNumbers: [...earlierUnwatched.map((e) => e.episodeNumber), ep.episodeNumber],
                watched: true,
              );
              if (mounted) _maybeCelebrate();
            } catch (_) {
              if (mounted) {
                setState(() {
                  for (final e in earlierUnwatched) {
                    _watchedEpisodes[e.key] = false;
                  }
                  _watchedEpisodes[ep.key] = false;
                });
              }
              _showSaveError();
            }
            return;
          }
        }
      }
    }

    try {
      await library.markEpisodeWatched(
        uid: uid,
        tmdbId: item.tmdbId,
        season: ep.seasonNumber,
        episode: ep.episodeNumber,
        watched: true,
      );
      if (mounted) _maybeCelebrate();
    } catch (_) {
      if (mounted) setState(() => _watchedEpisodes[ep.key] = false);
      _showSaveError();
    }
  }

  Future<_GapPromptChoice?> _askMarkPreviousEpisodes({bool rewatch = false}) {
    return showDialog<_GapPromptChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(rewatch ? context.tr('rewatch.previousTitle') : 'Marquer les épisodes précédents ?'),
        content: Text(rewatch
            ? context.tr('rewatch.previousBody')
            : 'Veux-tu marquer tous les épisodes précédents comme vus ?'),
        actions: [
          SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.of(context).pop(_GapPromptChoice.yes),
                    child: const Text('OUI'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(_GapPromptChoice.no),
                    child: const Text('NON'),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton(
                    onPressed: () => Navigator.of(context).pop(_GapPromptChoice.never),
                    child: const Text('JAMAIS POUR CETTE SÉRIE'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleSeason(int seasonNumber) async {
    final season = _seasonsByNumber[seasonNumber];
    if (season == null || season.episodes.isEmpty) return;
    final keys = season.episodes.map((e) => e.key).toList();
    final inRewatch = keys.where(_inRewatch).toList();
    if (inRewatch.isNotEmpty) return _toggleRewatchedSeason(inRewatch);
    final episodeNumbers = season.episodes.map((e) => e.episodeNumber).toList();
    final fullyWatched = keys.every((k) => _watchedEpisodes[k] ?? false);

    if (fullyWatched) {
      // Already fully watched implies already followed.
      final item = await _ensureFollowed();
      if (item == null) return;
      final uid = context.read<AuthProvider>().user!.uid;
      final library = context.read<LibraryService>();

      final choice = await _askRewatchChoice(
        showWatchedOnce: keys.any((k) => (_rewatchCounts[k] ?? 0) > 0),
      );
      if (!mounted || choice == null) return;
      if (choice == _RewatchChoice.rewatch) {
        AppSounds.play(context, Sfx.check);
        final previousCounts = {for (final k in keys) k: _rewatchCounts[k] ?? 0};
        final watchedAtBefore = Map.of(_knownWatchedAt);
        setState(() {
          for (final k in keys) {
            _rewatchCounts[k] = previousCounts[k]! + 1;
          }
        });
        _suggestRewatch(keys, watchedAtBefore);
        try {
          await library.incrementRewatch(uid: uid, tmdbId: item.tmdbId, episodeKeys: keys);
        } catch (_) {
          if (mounted) {
            setState(() {
              for (final k in keys) {
                _rewatchCounts[k] = previousCounts[k]!;
              }
            });
          }
          _showSaveError();
        }
        return;
      }
      if (choice == _RewatchChoice.watchedOnce) {
        final previousCounts = {for (final k in keys) k: _rewatchCounts[k] ?? 0};
        setState(() {
          for (final k in keys) {
            _rewatchCounts[k] = 0;
          }
        });
        try {
          await library.resetRewatch(uid: uid, tmdbId: item.tmdbId, episodeKeys: keys);
        } catch (_) {
          if (mounted) {
            setState(() {
              for (final k in keys) {
                _rewatchCounts[k] = previousCounts[k]!;
              }
            });
          }
          _showSaveError();
        }
        return;
      }
      AppSounds.play(context, Sfx.uncheck);
      setState(() {
        for (final k in keys) {
          _watchedEpisodes[k] = false;
        }
      });
      try {
        await library.markSeasonWatched(
          uid: uid,
          tmdbId: item.tmdbId,
          season: seasonNumber,
          episodeNumbers: episodeNumbers,
          watched: false,
        );
      } catch (_) {
        if (mounted) {
          setState(() {
            for (final k in keys) {
              _watchedEpisodes[k] = true;
            }
          });
        }
        _showSaveError();
      }
      return;
    }

    // Not fully watched yet: mark it instantly, even if not followed yet.
    AppSounds.play(context, Sfx.check);
    setState(() {
      for (final k in keys) {
        _watchedEpisodes[k] = true;
      }
    });
    final item = await _ensureFollowed();
    if (item == null) {
      if (mounted) {
        setState(() {
          for (final k in keys) {
            _watchedEpisodes[k] = false;
          }
        });
      }
      return;
    }
    final uid = context.read<AuthProvider>().user!.uid;
    final library = context.read<LibraryService>();
    try {
      await library.markSeasonWatched(
        uid: uid,
        tmdbId: item.tmdbId,
        season: seasonNumber,
        episodeNumbers: episodeNumbers,
        watched: true,
      );
      if (mounted) _maybeCelebrate();
    } catch (_) {
      if (mounted) {
        setState(() {
          for (final k in keys) {
            _watchedEpisodes[k] = false;
          }
        });
      }
      _showSaveError();
    }
  }

  Future<void> _toggleAll() async {
    if (_rewatch != null) return _finishRewatch();
    final keys = _mainEpisodesInOrder.map((e) => e.key).toList();
    if (keys.isEmpty) return;

    if (_isFullyWatched) {
      // Already fully watched implies already followed.
      final item = await _ensureFollowed();
      if (item == null) return;
      final uid = context.read<AuthProvider>().user!.uid;
      final library = context.read<LibraryService>();

      final choice = await _askRewatchChoice(
        showWatchedOnce: keys.any((k) => (_rewatchCounts[k] ?? 0) > 0),
      );
      if (!mounted || choice == null) return;
      if (choice == _RewatchChoice.rewatch) {
        AppSounds.play(context, Sfx.check);
        final previousCounts = {for (final k in keys) k: _rewatchCounts[k] ?? 0};
        setState(() {
          for (final k in keys) {
            _rewatchCounts[k] = previousCounts[k]! + 1;
          }
        });
        try {
          await library.incrementRewatch(uid: uid, tmdbId: item.tmdbId, episodeKeys: keys);
        } catch (_) {
          if (mounted) {
            setState(() {
              for (final k in keys) {
                _rewatchCounts[k] = previousCounts[k]!;
              }
            });
          }
          _showSaveError();
        }
        return;
      }
      if (choice == _RewatchChoice.watchedOnce) {
        final previousCounts = {for (final k in keys) k: _rewatchCounts[k] ?? 0};
        final completedBefore = _completedRewatches;
        setState(() {
          for (final k in keys) {
            _rewatchCounts[k] = 0;
          }
          _completedRewatches = 0;
        });
        try {
          await library.resetRewatch(uid: uid, tmdbId: item.tmdbId, episodeKeys: keys, wholeSeries: true);
        } catch (_) {
          if (mounted) {
            setState(() {
              for (final k in keys) {
                _rewatchCounts[k] = previousCounts[k]!;
              }
              _completedRewatches = completedBefore;
            });
          }
          _showSaveError();
        }
        return;
      }
      AppSounds.play(context, Sfx.uncheck);
      setState(() {
        for (final k in keys) {
          _watchedEpisodes[k] = false;
        }
      });
      try {
        await library.setEpisodesWatched(uid: uid, tmdbId: item.tmdbId, episodeKeys: keys, watched: false);
      } catch (_) {
        if (mounted) {
          setState(() {
            for (final k in keys) {
              _watchedEpisodes[k] = true;
            }
          });
        }
        _showSaveError();
      }
      return;
    }

    // Not fully watched yet: mark it instantly, even if not followed yet.
    AppSounds.play(context, Sfx.check);
    setState(() {
      for (final k in keys) {
        _watchedEpisodes[k] = true;
      }
    });
    final item = await _ensureFollowed();
    if (item == null) {
      if (mounted) {
        setState(() {
          for (final k in keys) {
            _watchedEpisodes[k] = false;
          }
        });
      }
      return;
    }
    final uid = context.read<AuthProvider>().user!.uid;
    final library = context.read<LibraryService>();
    try {
      await library.setEpisodesWatched(uid: uid, tmdbId: item.tmdbId, episodeKeys: keys, watched: true);
      if (mounted) _maybeCelebrate();
    } catch (_) {
      if (mounted) {
        setState(() {
          for (final k in keys) {
            _watchedEpisodes[k] = false;
          }
        });
      }
      _showSaveError();
    }
  }

  Future<void> _openSimilar(SimilarMedia media) async {
    final matches = context
        .read<LibraryProvider>()
        .items
        .where((i) => i.tmdbId == media.id && i.type == media.type);
    if (!mounted) return;
    if (matches.isNotEmpty) {
      final item = matches.first;
      Navigator.of(context).push(appRoute(
        builder: (_) =>
            media.type == 'tv' ? ShowDetailScreen(libraryItem: item) : MovieDetailScreen(libraryItem: item),
      ));
    } else {
      Navigator.of(context).push(appRoute(
        builder: (_) => media.type == 'tv'
            ? ShowDetailScreen.preview(tmdbId: media.id)
            : MovieDetailScreen.preview(tmdbId: media.id),
      ));
    }
  }

  // "28 févr. 2026" rather than "28/2/2026".
  String _formatDate(DateTime date) => '${date.day} ${context.getMonths()[date.month - 1].toLowerCase()} ${date.year}';

  Widget _buildAboutTab(TvDetails details) {
    final String? yearRange;
    if (details.firstAirYear == null) {
      yearRange = null;
    } else if (!details.isEnded) {
      yearRange = '${details.firstAirYear} – présent';
    } else if (details.lastAirYear != null && details.lastAirYear != details.firstAirYear) {
      yearRange = '${details.firstAirYear} – ${details.lastAirYear}';
    } else {
      yearRange = '${details.firstAirYear}';
    }

    final libraryItem = _libraryItem;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        WatchProvidersRow(future: _watchProvidersFuture),
        InfoCard(
          yearRange: yearRange,
          genres: details.genres,
          voteAverage: details.voteAverage,
          overview: details.overview,
          runtimeMinutes: details.episodeRunTime,
          addedCaption: libraryItem != null
              ? 'Ajoutée à ta bibliothèque le ${_formatDate(libraryItem.addedAt)}'
              : 'Pas encore suivie',
        ),
        ImageGalleryRow(future: _imagesFuture),
        CastRow(future: _creditsFuture),
        SimilarRow(
          title: 'Tu pourrais aussi aimer',
          future: _similarFuture,
          onTap: _openSimilar,
        ),
      ],
    );
  }

  List<EpisodeRef> _getAllEpisodes() {
    final episodes = <EpisodeRef>[];
    for (final season in _seasonsByNumber.values) {
      episodes.addAll(season.episodes);
    }
    episodes.sort((a, b) {
      final aSeason = a.seasonNumber.compareTo(b.seasonNumber);
      if (aSeason != 0) return aSeason;
      return a.episodeNumber.compareTo(b.episodeNumber);
    });
    return episodes;
  }

  int _findEpisodeIndex(EpisodeRef episode) {
    final all = _getAllEpisodes();
    return all.indexWhere((e) => e.key == episode.key);
  }

  Widget _buildNextEpisodeCard(EpisodeRef ep) {
    final watched = _isChecked(ep.key);
    final allEpisodes = _getAllEpisodes();
    final initialIndex = _findEpisodeIndex(ep);

    return GestureDetector(
      onTap: () => showEpisodeDetailSheet(
        context,
        episodes: allEpisodes,
        initialIndex: initialIndex,
        watchedMap: _checkedMap,
        onToggleWatched: (episode, newWatched) => _toggleEpisode(episode),
      ),
      child: Container(
        decoration: BoxDecoration(color: context.colorSurfaceVariant, borderRadius: BorderRadius.circular(8)),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 96,
                height: 60,
                child: ep.stillPath != null
                    ? CachedNetworkImage(imageUrl: '${TmdbConfig.imageBaseUrlSmall}${ep.stillPath}', fit: BoxFit.cover)
                    : Container(color: context.colorSurface, child: Icon(Icons.tv, color: context.colorTextSecondary)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'S${ep.seasonNumber.toString().padLeft(2, '0')} | E${ep.episodeNumber.toString().padLeft(2, '0')}',
                    style: TextStyle(color: context.colorTextSecondary, fontWeight: FontWeight.w700, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  Text(ep.name,
                      style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
                ],
              ),
            ),
            const SizedBox(width: 8),
            RoundCheck(checked: watched, onTap: () => _toggleEpisode(ep)),
          ],
        ),
      ),
    );
  }

  Widget _buildCaughtUpCard(TvDetails details) {
    final done = details.isEnded && _totalMainEpisodes > 0;
    return Container(
      decoration: BoxDecoration(color: context.colorSurfaceVariant, borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.all(20),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(done ? 'Terminée' : 'À jour', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 4),
          Text(
            done ? "C'est tout, les sériévores !" : 'En attente du prochain épisode.',
            style: TextStyle(color: context.colorTextSecondary),
            textAlign: TextAlign.center,
          ),
          if (_canRewatch) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _startRewatch,
              icon: Icon(Icons.replay, size: 18, color: context.colorAccentText),
              label: Text(context.tr('rewatch.start')),
              style: OutlinedButton.styleFrom(foregroundColor: context.colorTextPrimary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEpisodeRow(EpisodeRef ep) {
    final watched = _isChecked(ep.key);
    final rewatchCount = _rewatchCounts[ep.key] ?? 0;
    final subtitleParts = <String>[
      if (ep.airDate != null) formatFrDate(ep.airDate!),
      if (rewatchCount > 0) '+$rewatchCount revue${rewatchCount > 1 ? "s" : ""}',
    ];
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: 64,
          height: 40,
          child: ep.stillPath != null
              ? CachedNetworkImage(imageUrl: '${TmdbConfig.imageBaseUrlSmall}${ep.stillPath}', fit: BoxFit.cover)
              : Container(
                  color: context.colorSurfaceVariant,
                  child: Icon(Icons.tv, color: context.colorTextSecondary, size: 18),
                ),
        ),
      ),
      title: Text('${ep.episodeNumber}. ${ep.name}', style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: subtitleParts.isEmpty ? null : Text(subtitleParts.join(' · ')),
      trailing: RoundCheck(checked: watched, onTap: () => _toggleEpisode(ep)),
      onTap: () {
        final allEpisodes = _getAllEpisodes();
        final initialIndex = _findEpisodeIndex(ep);
        showEpisodeDetailSheet(
          context,
          episodes: allEpisodes,
          initialIndex: initialIndex,
          watchedMap: _checkedMap,
          onToggleWatched: (episode, newWatched) => _toggleEpisode(episode),
        );
      },
    );
  }

  Widget _buildSeasonSection(SeasonSummary summary, bool isEnded, bool isCancelled) {
    final expanded = _expandedSeasons.contains(summary.seasonNumber);
    // During a rewatch, the seasons it covers count what has been rewatched.
    final rewatched = [
      for (final e in _seasonsByNumber[summary.seasonNumber]?.episodes ?? const <EpisodeRef>[])
        if (_inRewatch(e.key)) _rewatch!.isDone(e.key),
    ];
    final watchedCount = rewatched.isEmpty
        ? _watchedCountForSeason(summary.seasonNumber)
        : rewatched.where((done) => done).length;
    final total = rewatched.isEmpty ? summary.episodeCount : rewatched.length;
    final ratio = total == 0 ? 0.0 : watchedCount / total;
    final fullyWatched = total > 0 && watchedCount >= total;
    final barColor = fullyWatched
        ? (isEnded ? watchedSeriesColor(isCancelled: isCancelled) : Colors.green)
        : context.colorAccent;
    final seasonDetails = _seasonsByNumber[summary.seasonNumber];

    return Column(
      children: [
        InkWell(
          onTap: () => setState(() {
            if (expanded) {
              _expandedSeasons.remove(summary.seasonNumber);
            } else {
              _expandedSeasons.add(summary.seasonNumber);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                RotateWidget(
                  isRotated: expanded,
                  child: Icon(Icons.expand_more, color: context.colorTextSecondary),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(summary.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                Text('$watchedCount/$total', style: TextStyle(color: context.colorTextSecondary, fontSize: 13)),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () => _toggleSeason(summary.seasonNumber),
                  child: Icon(
                    fullyWatched ? Icons.check_circle : Icons.check_circle_outline,
                    color: fullyWatched ? barColor : context.colorTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: AnimatedProgressBar(
              value: ratio,
              color: barColor,
              backgroundColor: context.colorSurfaceVariant,
            ),
          ),
        ),
        ExpandCollapseWidget(
          isExpanded: expanded,
          child: Column(
            children: [
              if (seasonDetails != null)
                ...seasonDetails.episodes.map(_buildEpisodeRow)
              else
                const EpisodeRowsSkeleton(),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSpecialsSection() {
    final expanded = _expandedSeasons.contains(0);
    final seasonDetails = _seasonsByNumber[0];
    final total = seasonDetails?.episodes.length ?? 0;
    final watchedCount = _watchedCountForSeason(0);
    final fullyWatched = total > 0 && watchedCount >= total;

    return Column(
      children: [
        InkWell(
          onTap: () => setState(() {
            if (expanded) {
              _expandedSeasons.remove(0);
            } else {
              _expandedSeasons.add(0);
            }
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                RotateWidget(
                  isRotated: expanded,
                  child: Icon(Icons.expand_more, color: context.colorTextSecondary),
                ),
                const SizedBox(width: 4),
                const Expanded(
                  child: Text('Spéciaux', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                Text('$watchedCount/$total', style: TextStyle(color: context.colorTextSecondary, fontSize: 13)),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: () => _toggleSeason(0),
                  child: Icon(
                    fullyWatched ? Icons.check_circle : Icons.check_circle_outline,
                    color: fullyWatched ? context.colorAccent : context.colorTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        ExpandCollapseWidget(
          isExpanded: expanded,
          child: seasonDetails != null
              ? Column(children: seasonDetails.episodes.map(_buildEpisodeRow).toList())
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildEpisodesTab(TvDetails details) {
    final next = _nextEpisode;
    final run = _rewatch;
    final nextRewatch = _nextRewatchEpisode;
    final seasons = details.seasons.where((s) => s.seasonNumber >= 1).toList()
      ..sort((a, b) => a.seasonNumber.compareTo(b.seasonNumber));

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (run != null) ...[
          RewatchHeader(
            title: rewatchTitle(context, run, _fullRewatches),
            onStop: _stopRewatch,
          ),
          if (nextRewatch != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _buildNextEpisodeCard(nextRewatch),
            ),
          RewatchProgress(done: run.done.length, total: run.done.length + run.left.length),
        ],
        if (run == null || (next != null && showsNewEpisodeDuring(run, next))) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(run == null ? 'DÉMARRER LE SUIVI' : context.tr('rewatch.newEpisode'),
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: context.colorTextSecondary)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: next != null ? _buildNextEpisodeCard(next) : _buildCaughtUpCard(details),
          ),
        ],
        const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('TOUS LES ÉPISODES',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: context.colorTextSecondary)),
              GestureDetector(
                onTap: _toggleAll,
                child: Icon(
                  _isFullyWatched && run == null ? Icons.check_circle : Icons.check_circle_outline,
                  color: _isFullyWatched && run == null
                      ? (details.isEnded
                            ? watchedSeriesColor(isCancelled: details.isCancelled)
                            : Colors.green)
                      : context.colorTextSecondary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        ...seasons.map((s) => _buildSeasonSection(s, details.isEnded, details.isCancelled)),
        if (details.hasSpecials) _buildSpecialsSection(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final details = _details;
    if (details == null) {
      if (_loadError) {
        return Scaffold(
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Impossible de charger cette série.',
                    style: TextStyle(color: context.colorTextSecondary)),
                const SizedBox(height: 12),
                FilledButton(onPressed: _load, child: const Text('Réessayer')),
              ],
            ),
          ),
        );
      }
      return const Scaffold(body: DetailScreenSkeleton());
    }

    return Scaffold(
      body: Stack(
        children: [
          RefreshIndicator(
            onRefresh: _refresh,
            child: Column(
            children: [
              _ShowBanner(
                heroTag: posterHeroTag('tv', widget.tmdbId),
                title: details.name,
                posterPath: details.posterPath,
                isEnded: details.isEnded,
                isCancelled: details.isCancelled,
                seasonCount: details.seasons.where((s) => s.seasonNumber >= 1).length,
                progress: _totalMainEpisodes > 0 ? _totalWatchedMain / _totalMainEpisodes : null,
                favorite: _favorite,
                notificationsEnabled: _notificationsEnabled,
                followed: _libraryItem != null,
                onToggleFavorite: _toggleFavorite,
                onToggleNotifications: _toggleNotifications,
                timesWatched: _isFullyWatched && _fullRewatches > 0 ? _fullRewatches + 1 : null,
                onRewatch: _canRewatch ? _startRewatch : null,
                onUnfollow: _unfollow,
                onAddToList: () => showAddToListSheet(
                  context,
                  tmdbId: widget.tmdbId,
                  type: 'tv',
                ),
              ),
              TabBar(
                controller: _tabController,
                indicatorColor: context.colorAccent,
                tabs: const [Tab(text: 'À PROPOS'), Tab(text: 'ÉPISODES')],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildAboutTab(details),
                    _buildEpisodesTab(details),
                  ],
                ),
              ),
            ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: AnimatedSlide(
        offset: _libraryItem == null ? Offset.zero : const Offset(0, 1),
        duration: const Duration(milliseconds: 300),
        child: AnimatedOpacity(
          opacity: _libraryItem == null ? 1 : 0,
          duration: const Duration(milliseconds: 300),
          child: AddBar(label: 'AJOUTER LA SÉRIE', onTap: _follow),
        ),
      ),
    );
  }
}

class _ShowBanner extends StatelessWidget {
  final String heroTag;
  final String title;
  final String? posterPath;
  final bool isEnded;
  final bool isCancelled;
  final int seasonCount;
  final double? progress;
  final bool favorite;
  final bool notificationsEnabled;
  final bool followed;
  final int? timesWatched;
  final VoidCallback? onRewatch;
  final VoidCallback onToggleFavorite;
  final VoidCallback onToggleNotifications;
  final VoidCallback onUnfollow;
  final VoidCallback onAddToList;

  const _ShowBanner({
    required this.heroTag,
    required this.title,
    required this.posterPath,
    required this.isEnded,
    required this.isCancelled,
    required this.seasonCount,
    required this.progress,
    required this.favorite,
    required this.notificationsEnabled,
    required this.followed,
    this.timesWatched,
    this.onRewatch,
    required this.onToggleFavorite,
    required this.onToggleNotifications,
    required this.onUnfollow,
    required this.onAddToList,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 220,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Hero(
            tag: heroTag,
            child: posterPath != null
                ? CachedNetworkImage(
                    imageUrl: '${TmdbConfig.imageBaseUrlLarge}$posterPath',
                    fit: BoxFit.cover,
                  )
                : Container(color: context.colorSurfaceVariant),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black.withValues(alpha: 0.1), Colors.black.withValues(alpha: 0.85)],
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 4,
            right: 4,
            child: SafeArea(
              bottom: false,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  Row(
                    children: [
                      if (followed)
                        IconButton(
                          icon: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                            child: Icon(
                              favorite ? Icons.favorite : Icons.favorite_border,
                              key: ValueKey(favorite),
                              color: favorite ? Colors.redAccent : Colors.white,
                            ),
                          ),
                          onPressed: onToggleFavorite,
                        ),
                      // Reminders can't be scheduled from the web build, so
                      // the bell would toggle without ever doing anything.
                      if (followed && NotificationService.isSupported)
                        IconButton(
                          icon: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 200),
                            transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                            child: Icon(
                              notificationsEnabled ? Icons.notifications_active : Icons.notifications_none,
                              key: ValueKey(notificationsEnabled),
                              color: notificationsEnabled ? context.colorAccent : Colors.white,
                            ),
                          ),
                          onPressed: onToggleNotifications,
                        ),
                      if (followed)
                        PopupMenuButton<void>(
                          icon: const Icon(Icons.more_vert, color: Colors.white),
                          color: context.colorSurface,
                          itemBuilder: (context) => [
                            if (onRewatch != null)
                              PopupMenuItem(
                                onTap: onRewatch,
                                child: Text(context.tr('rewatch.start')),
                              ),
                            PopupMenuItem(
                              onTap: onAddToList,
                              child: Text(context.tr('media.addToList')),
                            ),
                            PopupMenuItem(
                              onTap: onUnfollow,
                              child: Text(context.tr('media.removeFromLibrary')),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '$seasonCount saison${seasonCount > 1 ? 's' : ''} • ${context.tr(isCancelled ? 'series.statusCancelled' : isEnded ? 'series.statusEnded' : 'series.statusOngoing')}'
                  '${timesWatched == null ? '' : ' • ${context.tr('rewatch.timesWatched').replaceAll('{n}', '$timesWatched')}'}',
                  style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          if (progress != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedProgressBar(
                value: progress!,
                color: progress! >= 1.0
                    ? (isEnded ? watchedSeriesColor(isCancelled: isCancelled) : Colors.green)
                    : context.colorAccent,
                backgroundColor: Colors.black45,
              ),
            ),
        ],
      ),
    );
  }
}
