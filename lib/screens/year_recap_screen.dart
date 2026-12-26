import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../l10n/localization_context.dart';
import '../logic/year_recap.dart';
import '../providers/auth_provider.dart';
import '../providers/library_provider.dart';
import '../recap/recap_film.dart';
import '../services/tmdb_service.dart';
import '../theme/app_theme.dart';

/// The date the recap goes by; tests set their own.
@visibleForTesting
DateTime Function() recapClock = DateTime.now;

/// The year to show by default: the previous year for the whole of January
/// (it just ended and is the more interesting recap), the current year
/// otherwise.
int currentRecapYear() {
  final now = recapClock();
  return now.month == 1 ? now.year - 1 : now.year;
}

/// The window during which the recap is relevant enough to surface on the
/// profile screen — same Dec 26 - Jan 31 range as the auto-popup.
bool isRecapSeason() {
  final now = recapClock();
  return (now.month == 12 && now.day >= 26) || now.month == 1;
}

class YearRecapScreen extends StatefulWidget {
  final int year;

  /// Whether the app opened it by itself, as it does once a year.
  final bool autoOpened;

  const YearRecapScreen({super.key, required this.year, this.autoOpened = false});

  @override
  State<YearRecapScreen> createState() => _YearRecapScreenState();
}

class _YearRecapScreenState extends State<YearRecapScreen> {
  YearRecap? _recap;
  bool _error = false;
  late final LibraryProvider _library;

  @override
  void initState() {
    super.initState();
    _library = context.read<LibraryProvider>()..addListener(_loadOnceReady);
    _loadOnceReady();
  }

  // Before the library's first snapshot, `items` is an empty placeholder and
  // would make for an empty recap.
  void _loadOnceReady() {
    if (!_library.isLoaded) return;
    _library.removeListener(_loadOnceReady);
    _load();
  }

  @override
  void dispose() {
    _library.removeListener(_loadOnceReady);
    super.dispose();
  }

  Future<void> _load() async {
    final items = _library.items;
    final tmdb = context.read<TmdbService>();
    try {
      final recap = await computeYearRecap(items: items, tmdb: tmdb, year: widget.year);
      if (mounted) setState(() => _recap = recap);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Widget _message(String text) => Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 16),
        ),
      );

  // Anything other than the recap itself. These had no way out on screen.
  Widget _closable(Widget child) => SafeArea(
        child: Stack(
          children: [
            Center(child: child),
            Positioned(
              top: 16,
              right: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                tooltip: context.tr('recap.close'),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final recap = _recap;
    final user = context.read<AuthProvider>().user;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: _error
          ? _closable(_message(context.tr('recap.error')))
          : recap == null
              ? _closable(const CircularProgressIndicator())
              : recap.isEmpty
                  ? _closable(_message(context.tr('recap.empty')))
                  // A phone-shaped screen on a desktop browser.
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: RecapFilm(
                          recap: recap,
                          viewer: user?.displayName ?? user?.email?.split('@').first ?? '',
                          onClose: () => Navigator.of(context).pop(),
                          autoOpened: widget.autoOpened,
                        ),
                      ),
                    ),
    );
  }
}
