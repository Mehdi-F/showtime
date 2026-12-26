import 'package:flutter/material.dart';
import '../l10n/localization_context.dart';
import '../models/rewatch_run.dart';
import '../theme/app_theme.dart';
import 'animated_progress_bar.dart';

/// "2e visionnage", or just "Revisionnage" when it starts from a later
/// season and so won't add up to a whole new viewing.
String rewatchTitle(BuildContext context, RewatchRun run, int completedRewatches) => run.full
    ? context.tr('rewatch.nth').replaceAll('{n}', '${completedRewatches + 2}')
    : context.tr('rewatch.label');

/// Section title of the rewatch on a show's page, with the way out of it.
class RewatchHeader extends StatelessWidget {
  final String title;
  final VoidCallback onStop;

  const RewatchHeader({super.key, required this.title, required this.onStop});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(
        children: [
          Icon(Icons.replay, size: 16, color: context.colorAccentText),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: context.colorAccentText),
            ),
          ),
          TextButton(
            onPressed: onStop,
            style: TextButton.styleFrom(foregroundColor: context.colorTextSecondary),
            child: Text(context.tr('rewatch.stop')),
          ),
        ],
      ),
    );
  }
}

class RewatchProgress extends StatelessWidget {
  final int done;
  final int total;

  const RewatchProgress({super.key, required this.done, required this.total});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: AnimatedProgressBar(
              value: total == 0 ? 0 : done / total,
              color: context.colorAccent,
              backgroundColor: context.colorSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            context.tr('rewatch.progress').replaceAll('{done}', '$done').replaceAll('{total}', '$total'),
            style: TextStyle(color: context.colorTextSecondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// [showRewatchStartSheet]'s answer for "pick up where I am".
const rewatchResume = -1;

/// Asks where to rewatch from. Returns the first season, [rewatchResume], or
/// null. [resumeCount] is how many episodes were already marked as rewatched
/// before tracking; null hides that choice.
Future<int?> showRewatchStartSheet(
  BuildContext context, {
  required List<int> seasons,
  required String Function(int season) seasonName,
  int? resumeCount,
}) {
  return showModalBottomSheet<int>(
    context: context,
    backgroundColor: context.colorSurface,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                context.tr('rewatch.startFrom'),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 12),
                children: [
                  if (resumeCount != null)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      leading: Icon(Icons.play_arrow_rounded, color: context.colorAccentText),
                      title: Text(
                        context.tr('rewatch.resume'),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        context
                            .tr(resumeCount > 1 ? 'rewatch.resumeCounts' : 'rewatch.resumeCount')
                            .replaceAll('{n}', '$resumeCount'),
                        style: TextStyle(color: context.colorTextSecondary),
                      ),
                      onTap: () => Navigator.of(context).pop(rewatchResume),
                    ),
                  for (final (i, season) in seasons.indexed)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                      leading: Icon(
                        i == 0 ? Icons.replay : Icons.skip_next_outlined,
                        color: i == 0 ? context.colorAccentText : context.colorTextSecondary,
                      ),
                      title: Text(
                        i == 0 ? context.tr('rewatch.fromStart') : seasonName(season),
                        style: TextStyle(fontWeight: i == 0 ? FontWeight.w700 : FontWeight.w500),
                      ),
                      onTap: () => Navigator.of(context).pop(season),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<bool> showRewatchConfirm(
  BuildContext context, {
  required String title,
  required String body,
  required String confirm,
  required String cancel,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: context.colorSurface,
      title: Text(title),
      content: Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(cancel)),
        FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(confirm)),
      ],
    ),
  );
  return answer ?? false;
}
