import 'dart:async';

import '../exceptions/app_exception.dart';
import 'concurrency.dart';

/// Progress of a [loadTitles] run.
class TitleLoad {
  /// When the screen may reveal its content: once every title stored on the
  /// device has been read — and, if some titles aren't stored yet (first
  /// launch, or a title just added elsewhere), once those arrived too or
  /// [loadTitles]'s `patience` ran out, whichever comes first.
  final Future<void> readyToShow;

  /// When every title has either resolved or definitively failed.
  final Future<void> done;

  const TitleLoad(this.readyToShow, this.done);
}

Duration _defaultRetryDelay(int attempt) => Duration(seconds: 2 + attempt * 3);

/// Resolves library titles in two passes so a screen paints once, complete
/// and in its final order, instead of filling in title by title:
///
/// 1. everything already on the device (`resolve(item, true)`), no network,
///    which takes a few milliseconds per title;
/// 2. whatever was missing, from TMDB (`resolve(item, false)`), with retries,
///    so a timeout on a bad connection no longer leaves a title silently
///    missing until a manual refresh.
///
/// [onResult] / [onFailure] only record results; [repaint] (a setState) is
/// called once after pass 1 and then in batches during pass 2.
TitleLoad loadTitles<T, R>({
  required List<T> items,
  required Future<R> Function(T item, bool localOnly) resolve,
  required void Function(T item, R result) onResult,
  required void Function(T item) onFailure,
  required void Function() repaint,
  Duration patience = const Duration(seconds: 6),
  int networkConcurrency = 8,
  Duration Function(int attempt) retryDelay = _defaultRetryDelay,
}) {
  final ready = Completer<void>();
  void markReady() {
    if (!ready.isCompleted) ready.complete();
  }

  Future<void> run() async {
    final missing = <int>[];
    await forEachBounded(List<int>.generate(items.length, (i) => i), 12, (i) async {
      try {
        onResult(items[i], await resolve(items[i], true));
      } catch (_) {
        missing.add(i);
      }
    });
    repaint();
    if (missing.isEmpty) {
      markReady();
      return;
    }

    // Keep the screen's own priority order (most relevant first).
    missing.sort();
    final patienceTimer = Timer(patience, markReady);
    Timer? batchTimer;
    void scheduleRepaint() {
      batchTimer ??= Timer(const Duration(milliseconds: 150), () {
        batchTimer = null;
        repaint();
      });
    }

    await forEachBounded(missing, networkConcurrency, (i) async {
      final item = items[i];
      for (var attempt = 0;; attempt++) {
        try {
          onResult(item, await resolve(item, false));
          break;
        } catch (e) {
          final gone = e is TmdbException && e.statusCode == 404;
          if (gone || attempt >= 2) {
            onFailure(item);
            break;
          }
          await Future<void>.delayed(retryDelay(attempt));
        }
      }
      scheduleRepaint();
    });

    patienceTimer.cancel();
    batchTimer?.cancel();
    repaint();
    markReady();
  }

  final done = run();
  // A failure inside run() must not leave the screen on its skeleton.
  unawaited(done.catchError((Object _) => markReady()));
  return TitleLoad(ready.future, done.catchError((Object _) {}));
}
