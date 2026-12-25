import '../models/library_item.dart';
import 'notification_service.dart';
import 'tmdb_service.dart';

/// Reminders used to be scheduled only from a show's page, so after one
/// episode aired the next reminder only existed if that page was opened
/// again. This re-schedules every show that has its bell on, from the
/// cached TMDB data, once per session and when the global switch changes.
Future<void> syncEpisodeReminders({
  required List<LibraryItem> items,
  required TmdbService tmdb,
  required bool enabled,
}) async {
  if (!NotificationService.isSupported) return;
  final notifications = NotificationService.instance;
  if (!enabled) {
    await notifications.cancelAll();
    return;
  }
  for (final item in items) {
    if (item.type != 'tv' || !item.notificationsEnabled) continue;
    try {
      final details = await tmdb.getTvDetails(item.tmdbId);
      final airDate = details.nextEpisodeToAir?.airDate;
      if (airDate == null) {
        await notifications.cancelShowReminder(item.tmdbId);
      } else {
        await notifications.scheduleShowReminder(
          tmdbId: item.tmdbId,
          showName: details.name,
          episodeAirDate: airDate,
        );
      }
    } catch (_) {
      // One show failing (offline, TMDB hiccup) shouldn't stop the others.
    }
  }
}
