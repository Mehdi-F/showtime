import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../ambiance/ambiance.dart';
import '../config/constants.dart';
import '../sound/app_sounds.dart';

enum AppThemeMode { light, dark, auto }

class SettingsProvider extends ChangeNotifier {
  static const _themeModeKey = 'settings_theme_mode';
  static const _languageKey = 'settings_language';
  static const _ambianceKey = 'settings_ambiance';
  static const _alwaysAnimateKey = 'settings_always_animate';
  static const _soundsKey = 'settings_sounds';
  static const _enableNotificationsKey = 'settings_enable_notifications';

  AppThemeMode _themeMode = AppThemeMode.auto;
  String _language = 'fr'; // 'fr' or 'en'
  bool _enableNotifications = true;
  Ambiance? _ambianceChoice; // null: follows the calendar
  bool _alwaysAnimate = false;

  AppThemeMode get themeMode => _themeMode;
  String get language => _language;
  bool get enableNotifications => _enableNotifications;
  /// Keeps every animation even when the device asks for fewer, which some
  /// phones do by themselves to save battery.
  bool get alwaysAnimate => _alwaysAnimate;
  bool get soundsEnabled => AppSounds.enabled;

  /// The one picked in the settings ([Ambiance.none]: turned off), or null to
  /// follow the calendar.
  Ambiance? get ambianceChoice => _ambianceChoice;
  Ambiance get ambiance => _ambianceChoice ?? ambianceOn(ambianceClock());

  SettingsProvider() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _themeMode = AppThemeMode.values[prefs.getInt(_themeModeKey) ?? 2]; // default to auto
    _language = prefs.getString(_languageKey) ?? 'fr';
    _enableNotifications = prefs.getBool(_enableNotificationsKey) ?? true;
    AppSounds.enabled = prefs.getBool(_soundsKey) ?? true;
    _ambianceChoice = _savedChoice(prefs);
    _alwaysAnimate = savedAlwaysAnimate(prefs);
    notifyListeners();
  }

  static Ambiance? _savedChoice(SharedPreferences prefs) => Ambiance.values.asNameMap()[prefs.getString(_ambianceKey)];

  /// For the opening screen, which comes before any provider.
  static Ambiance savedAmbiance(SharedPreferences prefs) => _savedChoice(prefs) ?? ambianceOn(ambianceClock());

  static bool savedAlwaysAnimate(SharedPreferences prefs) => prefs.getBool(_alwaysAnimateKey) ?? false;

  // These all notify *before* awaiting SharedPreferences on purpose: the
  // in-memory value is already correct at that point, and persistence is
  // slow enough on device that notifying afterwards made the UI look
  // frozen — the selection only appeared after leaving and re-entering
  // Settings. Persisting stays awaited so callers can still await the write.
  Future<void> setThemeMode(AppThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeModeKey, mode.index);
  }

  Future<void> setAmbiance(Ambiance? choice) async {
    _ambianceChoice = choice;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    if (choice == null) {
      await prefs.remove(_ambianceKey);
    } else {
      await prefs.setString(_ambianceKey, choice.name);
    }
  }

  Future<void> setSoundsEnabled(bool enabled) async {
    AppSounds.enabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_soundsKey, enabled);
  }

  Future<void> setAlwaysAnimate(bool always) async {
    _alwaysAnimate = always;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_alwaysAnimateKey, always);
  }

  Future<void> setLanguage(String lang) async {
    if (!AppConstants.supportedLanguages.contains(lang)) {
      throw ArgumentError('Unsupported language: $lang. Supported: ${AppConstants.supportedLanguages.join(", ")}');
    }
    _language = lang;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, lang);
  }

  Future<void> setEnableNotifications(bool enabled) async {
    _enableNotifications = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_enableNotificationsKey, enabled);
  }
}
