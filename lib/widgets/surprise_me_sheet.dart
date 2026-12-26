import 'dart:math';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/tmdb_config.dart';
import '../l10n/localization_context.dart';
import '../models/library_item.dart';
import '../providers/library_provider.dart';
import '../screens/movie_detail_screen.dart';
import '../screens/show_detail_screen.dart';
import '../services/tmdb_service.dart';
import '../sound/app_sounds.dart';
import '../theme/app_theme.dart';
import '../utils/concurrency.dart';
import 'app_page_route.dart';

class _Candidate {
  final LibraryItem item;
  final String? title;
  final String? posterPath;

  _Candidate({required this.item, required this.title, required this.posterPath});
}

void showSurpriseMeSheet(BuildContext context) {
  final items = context.read<LibraryProvider>().items;
  showModalBottomSheet(
    context: context,
    backgroundColor: context.colorSurface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _SurpriseSheet(items: items, tmdb: context.read<TmdbService>()),
  );
}

class _SurpriseSheet extends StatefulWidget {
  final List<LibraryItem> items;
  final TmdbService tmdb;

  const _SurpriseSheet({required this.items, required this.tmdb});

  @override
  State<_SurpriseSheet> createState() => _SurpriseSheetState();
}

class _SurpriseSheetState extends State<_SurpriseSheet> {
  List<_Candidate> _pool = [];
  _Candidate? _pick;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _buildPool();
  }

  /// Surprise-me is meant to surface something untouched, not just
  /// something unfinished — so it excludes anything with any watch progress
  /// at all (any watched episode, or a watched movie), not only titles
  /// that are already fully finished.
  Future<void> _buildPool() async {
    final candidates = <_Candidate>[];
    await forEachBounded(widget.items, 8, (item) async {
      try {
        if (item.type == 'tv') {
          if (item.watchedEpisodes.values.any((w) => w)) return;
          final details = await widget.tmdb.getTvDetails(item.tmdbId);
          candidates.add(_Candidate(item: item, title: details.name, posterPath: details.posterPath));
        } else {
          if (item.watched) return;
          final details = await widget.tmdb.getMovieDetails(item.tmdbId);
          candidates.add(_Candidate(item: item, title: details.title, posterPath: details.posterPath));
        }
      } catch (_) {}
    });
    if (!mounted) return;
    final pool = [...candidates, ...candidates.where((c) => c.item.favorite)];
    setState(() {
      _pool = pool;
      _pick = pool.isEmpty ? null : pool[Random().nextInt(pool.length)];
      _loading = false;
    });
    if (pool.isNotEmpty) AppSounds.play(context, Sfx.dice);
  }

  void _reroll() {
    if (_pool.length <= 1) return;
    final current = _pick;
    final candidates = current == null ? _pool : _pool.where((c) => c.item.docId != current.item.docId).toList();
    AppSounds.play(context, Sfx.dice);
    setState(() => _pick = candidates[Random().nextInt(candidates.length)]);
  }

  void _watch() {
    final pick = _pick;
    if (pick == null) return;
    Navigator.of(context).pop();
    Navigator.of(context).push(appRoute(
      builder: (_) => pick.item.type == 'tv' ? ShowDetailScreen(libraryItem: pick.item) : MovieDetailScreen(libraryItem: pick.item),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final pick = _pick;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.tr('surprise.title'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 20),
            if (_loading)
              const SizedBox(height: 220, child: Center(child: CircularProgressIndicator()))
            else if (pick == null)
              SizedBox(
                height: 120,
                child: Center(
                  child: Text(context.tr('surprise.empty'), style: TextStyle(color: context.colorTextSecondary)),
                ),
              )
            else ...[
              SizedBox(
                height: 220,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: pick.posterPath != null
                      ? CachedNetworkImage(imageUrl: '${TmdbConfig.imageBaseUrlLarge}${pick.posterPath}', fit: BoxFit.cover)
                      : Container(
                          color: context.colorSurfaceVariant,
                          alignment: Alignment.center,
                          child: Icon(
                            pick.item.type == 'tv' ? Icons.tv : Icons.movie,
                            color: context.colorTextSecondary,
                            size: 48,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                pick.title ?? context.tr('surprise.notFound'),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: pick == null ? null : _watch, child: Text(context.tr('surprise.watch'))),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(onPressed: pick == null || _loading ? null : _reroll, child: Text(context.tr('surprise.reroll'))),
            ),
          ],
        ),
      ),
    );
  }
}
