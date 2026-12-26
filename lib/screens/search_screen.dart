import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/localization_context.dart';
import '../providers/settings_provider.dart';
import '../models/tmdb_models.dart';
import '../providers/auth_provider.dart';
import '../providers/library_provider.dart';
import '../services/tmdb_service.dart';
import '../services/library_service.dart';
import '../sound/app_sounds.dart';
import '../theme/app_theme.dart';
import '../widgets/app_page_route.dart';
import '../widgets/discover_poster_tile.dart';
import '../widgets/media_list_tile.dart';
import '../widgets/poster_hero_tag.dart';
import '../widgets/skeletons.dart';
import 'discover_grid_screen.dart';
import 'movie_detail_screen.dart';
import 'show_detail_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  List<TmdbSearchResult> _results = [];
  bool _loading = false;
  bool _showDiscover = true;
  String? _error;
  Timer? _debounce;
  int _searchToken = 0;

  late Future<List<SimilarMedia>> _topRatedTv;
  late Future<List<SimilarMedia>> _trendingTv;
  late Future<List<SimilarMedia>> _popularTv;
  late Future<List<SimilarMedia>> _trendingMovies;
  late Future<List<SimilarMedia>> _popularMovies;

  @override
  void initState() {
    super.initState();
    _loadDiscover();
  }

  void _loadDiscover() {
    final tmdb = context.read<TmdbService>();
    _topRatedTv = tmdb.getTopRatedTv();
    _trendingTv = tmdb.getTrending('tv');
    _popularTv = tmdb.getPopular('tv');
    _trendingMovies = tmdb.getTrending('movie');
    _popularMovies = tmdb.getPopular('movie');
  }

  Future<void> _refreshDiscover() async {
    setState(_loadDiscover);
    await Future.wait([_topRatedTv, _trendingTv, _popularTv, _trendingMovies, _popularMovies]);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() => _showDiscover = value.trim().isEmpty);
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() => _results = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 400), () => _runSearch(value));
  }

  Future<void> _runSearch(String query) async {
    if (query.trim().isEmpty) {
      setState(() => _results = []);
      return;
    }
    final token = ++_searchToken;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await context.read<TmdbService>().search(query);
      // A newer search may have superseded this one while it was in flight.
      if (!mounted || token != _searchToken) return;
      setState(() => _results = results);
    } catch (e) {
      if (!mounted || token != _searchToken) return;
      setState(() => _error = context.tr('explorer.searchFailed'));
    } finally {
      if (mounted && token == _searchToken) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    context.watch<SettingsProvider>();
    final uid = context.watch<AuthProvider>().user!.uid;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Container(
          height: 42,
          decoration: BoxDecoration(
            color: context.colorSurfaceVariant,
            borderRadius: BorderRadius.circular(21),
          ),
          child: TextField(
            controller: _controller,
            style: TextStyle(color: context.colorTextPrimary, fontSize: 15),
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              hintText: context.tr('explorer.search'),
              hintStyle: TextStyle(color: context.colorTextSecondary, fontSize: 15),
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              prefixIcon: Icon(Icons.search, color: context.colorTextSecondary, size: 20),
              prefixIconConstraints: const BoxConstraints(minWidth: 40),
              suffixIcon: _controller.text.isEmpty
                  ? null
                  : IconButton(
                      icon: Icon(Icons.close, color: context.colorTextSecondary, size: 18),
                      onPressed: () {
                        _controller.clear();
                        _onQueryChanged('');
                      },
                    ),
              suffixIconConstraints: const BoxConstraints(minWidth: 40),
            ),
            onChanged: _onQueryChanged,
            onSubmitted: (value) {
              _debounce?.cancel();
              _runSearch(value);
            },
          ),
        ),
      ),
      body: _showDiscover ? _buildDiscover() : _buildSearchResults(uid),
    );
  }

  Widget _buildSearchResults(String uid) {
    if (_loading) {
      return const MediaListSkeleton();
    }
    if (_error != null) {
      return Center(child: Text(_error!, style: TextStyle(color: context.colorTextSecondary)));
    }
    if (_results.isEmpty) {
      return Center(
        child: Text(context.tr('explorer.noResults'),
            textAlign: TextAlign.center, style: TextStyle(color: context.colorTextSecondary)),
      );
    }
    return Selector<LibraryProvider, Set<String>>(
      selector: (_, lib) => lib.items.map((i) => '${i.type}_${i.tmdbId}').toSet(),
      builder: (context, libraryKeys, _) {
        return ListView.builder(
          itemCount: _results.length,
          itemBuilder: (context, index) {
            final result = _results[index];
            final added = libraryKeys.contains('${result.mediaType}_${result.id}');
            void openDetail() {
              final items = context.read<LibraryProvider>().items;
              final item = items.where((i) => i.tmdbId == result.id && i.type == result.mediaType).firstOrNull;
              Navigator.of(context).push(appRoute(
                builder: (_) {
                  if (result.mediaType == 'tv') {
                    return item != null ? ShowDetailScreen(libraryItem: item) : ShowDetailScreen.preview(tmdbId: result.id);
                  }
                  return item != null ? MovieDetailScreen(libraryItem: item) : MovieDetailScreen.preview(tmdbId: result.id);
                },
              ));
            }

        final subtitle = result.mediaType == 'tv' ? context.tr('explorer.series') : context.tr('explorer.movie');

        return MediaListTile(
          posterPath: result.posterPath,
          title: result.year != null ? '${result.title} (${result.year})' : result.title,
          subtitle: subtitle,
          heroTag: posterHeroTag(result.mediaType, result.id),
          onTap: openDetail,
          trailing: IconButton(
            icon: Icon(
              added ? Icons.check_circle : Icons.add_circle_outline,
              color: added ? Colors.greenAccent : context.colorAccent,
            ),
            onPressed: () async {
              final library = context.read<LibraryService>();
              if (added) {
                await library.removeFromLibrary(uid: uid, tmdbId: result.id, type: result.mediaType);
              } else {
                AppSounds.play(context, Sfx.add);
                await library.addToLibrary(uid: uid, tmdbId: result.id, type: result.mediaType);
              }
            },
          ),
            );
          },
        );
      },
    );
  }

  Widget _buildDiscover() {
    return RefreshIndicator(
      onRefresh: _refreshDiscover,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const SizedBox(height: 8),
          const _BrowsePillRow(),
          const SizedBox(height: 20),
          _CategoryRow(
            title: context.tr('explorer.bestSeriesForYou'),
            future: _topRatedTv,
            mediaType: 'tv',
            fetchPage: (tmdb, page) => tmdb.getTopRatedTv(page: page),
          ),
          _CategoryRow(
            title: context.tr('explorer.seriesTrending'),
            future: _trendingTv,
            mediaType: 'tv',
            fetchPage: (tmdb, page) => tmdb.getTrending('tv', page: page),
          ),
          _CategoryRow(
            title: context.tr('explorer.popularInYourCountry'),
            future: _popularTv,
            mediaType: 'tv',
            fetchPage: (tmdb, page) => tmdb.getPopular('tv', page: page),
          ),
          const SizedBox(height: 8),
          _CategoryRow(
            title: context.tr('explorer.moviesTrending'),
            future: _trendingMovies,
            mediaType: 'movie',
            fetchPage: (tmdb, page) => tmdb.getTrending('movie', page: page),
          ),
          _CategoryRow(
            title: context.tr('explorer.popularMovies'),
            future: _popularMovies,
            mediaType: 'movie',
            fetchPage: (tmdb, page) => tmdb.getPopular('movie', page: page),
          ),
        ],
      ),
    );
  }
}

class _CategoryRow extends StatefulWidget {
  final String title;
  final Future<List<SimilarMedia>> future;
  final String mediaType;
  final Future<List<SimilarMedia>> Function(TmdbService tmdb, int page) fetchPage;

  const _CategoryRow({
    required this.title,
    required this.future,
    required this.mediaType,
    required this.fetchPage,
  });

  @override
  State<_CategoryRow> createState() => _CategoryRowState();
}

class _CategoryRowState extends State<_CategoryRow> {
  /// Titles the user followed while this row was on screen. They stay put
  /// so the + badge can flip to a check, instead of the poster evaporating
  /// under the finger that just tapped it. Cleared on a fresh fetch.
  final Set<String> _sticky = {};
  Set<String>? _lastFollowed;
  Future<List<SimilarMedia>>? _fetchedFor;

  static String _key(String type, int id) => '${type}_$id';

  /// Excludes anything already in the library. This used to be captured once
  /// and frozen for the life of the row, which quietly failed whenever the
  /// capture landed before the library stream had really settled: the row
  /// then kept showing followed titles for the rest of the session, with no
  /// way back short of a pull-to-refresh. Recomputing every build removes
  /// that whole class of timing bug; `_sticky` preserves the one behaviour
  /// the freeze was actually there for.
  List<SimilarMedia> _visible(List<SimilarMedia> data, LibraryProvider library) {
    if (!identical(_fetchedFor, widget.future)) {
      _fetchedFor = widget.future;
      _sticky.clear();
      _lastFollowed = null;
    }

    final followed = library.items.map((i) => _key(i.type, i.tmdbId)).toSet();
    final previous = _lastFollowed;
    if (previous != null) {
      // Anything followed since the last build was, by definition, on screen
      // a moment ago — keep it there.
      _sticky.addAll(followed.difference(previous));
    }
    _lastFollowed = followed;

    return data.where((m) {
      final key = _key(m.type, m.id);
      return !followed.contains(key) || _sticky.contains(key);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryProvider>();
    return FutureBuilder<List<SimilarMedia>>(
      future: widget.future,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data == null) return const SizedBox.shrink();
        // An empty `items` before the Firestore stream's first snapshot is
        // not an empty library, so don't render an unfiltered row against it.
        if (!library.isLoaded) return const SizedBox.shrink();
        final items = _visible(data, library);
        if (items.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                final tmdb = context.read<TmdbService>();
                Navigator.of(context).push(appRoute(
                  builder: (_) => DiscoverGridScreen(
                    mediaType: widget.mediaType,
                    title: widget.title,
                    fetchPage: (page) => widget.fetchPage(tmdb, page),
                    maxPages: 5,
                  ),
                ));
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                    Icon(Icons.chevron_right, color: context.colorTextSecondary),
                  ],
                ),
              ),
            ),
            SizedBox(
              height: 150,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                itemCount: items.length,
                itemBuilder: (context, index) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: DiscoverPosterTile(media: items[index], width: 100, height: 140),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BrowsePillRow extends StatelessWidget {
  const _BrowsePillRow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: _BrowsePill(
              icon: Icons.tv,
              label: context.tr('explorer.browseAllSeries'),
              mediaType: 'tv',
              screenTitle: context.tr('explorer.allSeries'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _BrowsePill(
              icon: Icons.movie,
              label: context.tr('explorer.browseAllMovies'),
              mediaType: 'movie',
              screenTitle: context.tr('explorer.allMovies'),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrowsePill extends StatelessWidget {
  final IconData icon;
  final String label;
  final String mediaType;
  final String screenTitle;

  const _BrowsePill({
    required this.icon,
    required this.label,
    required this.mediaType,
    required this.screenTitle,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.colorAccent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => Navigator.of(context).push(appRoute(
          builder: (_) => DiscoverGridScreen(mediaType: mediaType, title: screenTitle),
        )),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.black, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
