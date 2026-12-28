import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../ambiance/ambiance.dart';
import '../providers/auth_provider.dart';
import '../providers/library_provider.dart';
import '../providers/settings_provider.dart';
import '../services/library_export_service.dart';
import '../services/reminder_sync.dart';
import '../services/tmdb_service.dart';
import '../sound/app_sounds.dart';
import '../theme/app_theme.dart';
import '../widgets/motion_setting.dart';
import '../l10n/localization_context.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // context.tr() reads the language without subscribing, and a pushed
    // route isn't rebuilt when MaterialApp rebuilds — so without this the
    // whole page kept its old-language strings until you left and came
    // back. Watching here re-runs build() on every settings change.
    context.watch<SettingsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('settings.title')),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => Navigator.pop(context)),
      ),
      body: ListView(
        children: [
          _buildSection(context, context.tr('settings.appearance'), [
            _buildThemeOption(context),
            _buildAmbianceOption(context),
          ]),
          _buildSection(context, context.tr('settings.general'), [
            _buildLanguageOption(context),
            // Reminders are Android-only: the web build can't schedule them.
            _buildSoundsOption(context),
            _buildMotionOption(context),
            if (!kIsWeb) _buildNotificationsOption(context),
          ]),
          _buildSection(context, context.tr('settings.data'), [
            _buildExportTile(context),
            _buildCacheTile(context),
          ]),
          _buildSection(context, context.tr('settings.account'), [
            _buildLogoutTile(context),
          ]),
        ],
      ),
    );
  }

  Widget _buildSection(BuildContext context, String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Text(
            title.toUpperCase(),
            style: TextStyle(
              color: context.colorTextSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ),
        ...children,
      ],
    );
  }

  Widget _buildThemeOption(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('settings.theme'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildThemeChip(context, AppThemeMode.light, context.tr('settings.themeLight'), settings.themeMode == AppThemeMode.light),
                  const SizedBox(width: 8),
                  _buildThemeChip(context, AppThemeMode.dark, context.tr('settings.themeDark'), settings.themeMode == AppThemeMode.dark),
                  const SizedBox(width: 8),
                  _buildThemeChip(context, AppThemeMode.auto, context.tr('settings.themeAuto'), settings.themeMode == AppThemeMode.auto),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildThemeChip(BuildContext context, AppThemeMode mode, String label, bool selected) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => context.read<SettingsProvider>().setThemeMode(mode),
      selectedColor: context.colorAccent,
      labelStyle: TextStyle(
        color: selected ? Colors.black : context.colorTextPrimary,
        fontWeight: FontWeight.w700,
      ),
      backgroundColor: context.colorSurfaceVariant,
      side: BorderSide.none,
    );
  }

  Widget _buildAmbianceOption(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final choice = settings.ambianceChoice;
    final now = settings.ambiance;
    // On the calendar, says what it is showing: otherwise nothing tells
    // "automatic" from "off" outside of the festive periods.
    final hint = choice != null
        ? context.tr('ambiance.hint')
        : now == Ambiance.none
            ? context.tr('ambiance.autoIdle')
            : context.tr('ambiance.autoNow').replaceAll('{name}', context.tr(now.labelKey));
    Widget chip(Ambiance? value, String label) => ChoiceChip(
        // The chip itself takes the colour once selected.
        avatar: value == null || value == Ambiance.none || value == choice
            ? null
            : DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: value == Ambiance.pride ? null : value.accent,
                  gradient: value == Ambiance.pride ? const SweepGradient(colors: prideColors) : null,
                ),
                child: const SizedBox.square(dimension: 14),
              ),
        showCheckmark: false,
        label: Text(label),
        selected: choice == value,
        onSelected: (_) => context.read<SettingsProvider>().setAmbiance(value),
        selectedColor: context.colorAccent,
        labelStyle: TextStyle(
          color: choice == value ? Colors.black : context.colorTextPrimary,
          fontWeight: FontWeight.w700,
        ),
        backgroundColor: context.colorSurfaceVariant,
        side: BorderSide.none,
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(context.tr('ambiance.title'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          ),
          const SizedBox(height: 12),
          // All in view: the selected one would often be off-screen in a row.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Wrap(
              spacing: 8,
              children: [
                chip(null, context.tr('ambiance.auto')),
                chip(Ambiance.none, context.tr('ambiance.none')),
                for (final period in ambiancePeriods) chip(period.ambiance, context.tr(period.ambiance.labelKey)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(hint, style: TextStyle(color: context.colorTextSecondary, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _buildLanguageOption(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(context.tr('settings.language'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: settings.language,
              items: [
                DropdownMenuItem(value: 'fr', child: Text(context.tr('settings.languageFrench'))),
                DropdownMenuItem(value: 'en', child: Text(context.tr('settings.languageEnglish'))),
              ],
              onChanged: (value) {
                if (value != null) {
                  context.read<SettingsProvider>().setLanguage(value);
                }
              },
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                filled: true,
                fillColor: context.colorSurfaceVariant,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              ),
              style: TextStyle(color: context.colorTextPrimary),
            ),
          ],
        ),
      ),
    );
  }

  /// Only when it changes something: the device asks for fewer animations.
  Widget _buildMotionOption(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    if (!settings.alwaysAnimate && !MotionSetting.reducedByDevice(context)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SwitchListTile(
        title: Text(context.tr('settings.motion'), style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(context.tr('settings.motionDesc')),
        value: settings.alwaysAnimate,
        onChanged: settings.setAlwaysAnimate,
        activeColor: context.colorAccent,
        contentPadding: EdgeInsets.zero,
      ),
    );
  }

  Widget _buildSoundsOption(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) => SwitchListTile(
          title: Text(context.tr('settings.sounds'), style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(context.tr(kIsWeb ? 'settings.soundsDescWeb' : 'settings.soundsDesc')),
          value: settings.soundsEnabled,
          onChanged: (value) {
            settings.setSoundsEnabled(value);
            // Turned on: here is what it sounds like.
            AppSounds.play(context, Sfx.check);
          },
          activeColor: context.colorAccent,
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }

  Widget _buildNotificationsOption(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) => SwitchListTile(
          title: Text(context.tr('settings.notifications'), style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(context.tr('settings.notificationsDesc')),
          value: settings.enableNotifications,
          onChanged: (value) async {
            final library = context.read<LibraryProvider>();
            final tmdb = context.read<TmdbService>();
            await context.read<SettingsProvider>().setEnableNotifications(value);
            // This switch used to be saved but never read: turning it off
            // didn't stop anything. It now cancels or restores reminders.
            await syncEpisodeReminders(items: library.items, tmdb: tmdb, enabled: value);
          },
          activeColor: context.colorAccent,
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }

  Widget _buildExportTile(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        title: Text(context.tr('settings.exportLibrary'), style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(context.tr('settings.exportLibraryDesc')),
        trailing: Icon(Icons.chevron_right, color: context.colorTextSecondary),
        contentPadding: EdgeInsets.zero,
        onTap: () => _exportLibrary(context),
      ),
    );
  }

  Future<void> _exportLibrary(BuildContext context) async {
    final items = context.read<LibraryProvider>().items;
    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('settings.exportEmpty'))));
      return;
    }
    final tmdb = context.read<TmdbService>();
    final header = [
      context.tr('export.type'),
      context.tr('export.title'),
      context.tr('export.status'),
      context.tr('export.addedAt'),
      context.tr('export.favorite'),
      context.tr('export.completed'),
      context.tr('export.episodesWatched'),
      context.tr('export.episodesTotal'),
      context.tr('export.rewatches'),
    ];
    final tvLabel = context.tr('export.tv');
    final movieLabel = context.tr('export.movie');
    final yes = context.tr('common.yes');
    final no = context.tr('common.no');
    final watchingLabel = context.tr('export.statusWatching');
    final completedLabel = context.tr('export.statusCompleted');
    final planToWatchLabel = context.tr('export.statusPlanToWatch');
    String statusLabel(String status) => switch (status) {
          'watching' => watchingLabel,
          'completed' => completedLabel,
          'plan_to_watch' => planToWatchLabel,
          _ => status,
        };

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: context.colorSurface,
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 16),
            Expanded(child: Text(context.tr('settings.exportInProgress'))),
          ],
        ),
      ),
    );

    List<int> bytes;
    try {
      bytes = await buildLibraryCsvBytes(
        items: items,
        tmdb: tmdb,
        header: header,
        tvTypeLabel: tvLabel,
        movieTypeLabel: movieLabel,
        statusLabel: statusLabel,
        yesNo: (v) => v ? yes : no,
      );
    } catch (_) {
      if (context.mounted) Navigator.of(context).pop();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('settings.exportError'))));
      }
      return;
    }
    if (context.mounted) Navigator.of(context).pop();

    final fileName = 'showtime_export_${DateTime.now().toIso8601String().split('T').first}.csv';
    try {
      final path = await FilePicker.platform.saveFile(
        fileName: fileName,
        bytes: Uint8List.fromList(bytes),
      );
      if (context.mounted && path != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('settings.exportSuccess'))));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('settings.exportError'))));
      }
    }
  }

  Widget _buildCacheTile(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        title: Text(context.tr('settings.clearCache'), style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(context.tr('settings.clearCacheDesc')),
        trailing: Icon(Icons.chevron_right, color: context.colorTextSecondary),
        contentPadding: EdgeInsets.zero,
        onTap: () => _showClearCacheDialog(context),
      ),
    );
  }

  Widget _buildLogoutTile(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: ListTile(
        title: Text(context.tr('settings.logout'), style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.red)),
        contentPadding: EdgeInsets.zero,
        onTap: () => _showLogoutDialog(context),
      ),
    );
  }

  void _showClearCacheDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.colorSurface,
        title: Text(context.tr('settings.clearCacheConfirm')),
        content: Text(context.tr('settings.clearCacheConfirmDesc')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('common.cancel'))),
          TextButton(
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final tmdb = context.read<TmdbService>();
              final done = context.tr('settings.cacheClear');
              Navigator.pop(context);
              // Used to call an empty placeholder: the button did nothing.
              await tmdb.wipeCache();
              messenger.showSnackBar(SnackBar(content: Text(done), duration: const Duration(seconds: 2)));
            },
            child: Text(context.tr('common.delete')),
          ),
        ],
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.colorSurface,
        title: Text(context.tr('settings.logoutConfirm')),
        content: Text(context.tr('settings.logoutDesc')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('common.cancel'))),
          TextButton(
            onPressed: () {
              context.read<AuthProvider>().signOut();
              Navigator.pop(context);
            },
            child: Text(context.tr('settings.logout'), style: const TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}
