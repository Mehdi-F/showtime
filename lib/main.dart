import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:provider/provider.dart';
import 'firebase_options.dart';
import 'theme/app_theme.dart';
import 'services/auth_service.dart';
import 'services/library_service.dart';
import 'services/link_service.dart';
import 'services/lists_service.dart';
import 'services/tmdb_service.dart';
import 'services/notification_service.dart';
import 'services/reminder_sync.dart';
import 'providers/auth_provider.dart';
import 'providers/connectivity_provider.dart';
import 'providers/library_provider.dart';
import 'providers/lists_provider.dart';
import 'providers/settings_provider.dart';
import 'screens/login_screen.dart';
import 'screens/home_shell.dart';
import 'widgets/launch_intro.dart';
import 'widgets/motion_setting.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(LaunchIntro(app: _start()));
}

/// What the app can't be built without. The opening screen is already on.
Future<Widget> _start() async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // Firestore keeps a local copy of the library, so the first snapshot at
  // launch comes from the device instead of waiting on the network.
  FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: true);
  // Not before the first screen: see init.
  unawaited(LaunchIntro.finished.then((_) => NotificationService.instance.init()));
  return const ShowtimeApp();
}

class ShowtimeApp extends StatelessWidget {
  const ShowtimeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider(create: (_) => TmdbService()),
        Provider(create: (_) => LibraryService()),
        Provider(create: (_) => ListsService()),
        Provider(create: (_) => LinkService()),
        ChangeNotifierProvider(create: (_) => AuthProvider(AuthService())),
        ChangeNotifierProvider(create: (_) => ConnectivityProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (context) => LibraryProvider(context.read<LibraryService>())),
        ChangeNotifierProvider(create: (context) => ListsProvider(context.read<ListsService>())),
      ],
      child: Consumer<SettingsProvider>(
        builder: (context, settings, _) {
          ThemeMode themeMode = ThemeMode.dark;
          if (settings.themeMode == AppThemeMode.light) {
            themeMode = ThemeMode.light;
          } else if (settings.themeMode == AppThemeMode.auto) {
            themeMode = ThemeMode.system;
          }

          return MaterialApp(
            navigatorKey: NotificationService.instance.navigatorKey,
            title: 'Showtime',
            theme: buildAppTheme(isDark: false, ambiance: settings.ambiance),
            darkTheme: buildAppTheme(isDark: true, ambiance: settings.ambiance),
            themeMode: themeMode,
            builder: (context, child) => MotionSetting(child: child!),
            home: const AuthGate(),
          );
        },
      ),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.isRestoring) return const _LaunchScreen();
    final user = auth.user;
    if (user == null) return const LoginScreen();
    return _SignedInSession(
      key: ValueKey(user.uid),
      uid: user.uid,
      displayName: user.displayName,
      email: user.email,
      photoUrl: user.photoURL,
    );
  }
}

/// Shown for the moment it takes to restore the previous session at launch
/// (mostly on the web). Plain background first; a spinner only if it drags.
class _LaunchScreen extends StatefulWidget {
  const _LaunchScreen();

  @override
  State<_LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<_LaunchScreen> {
  bool _slow = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _slow = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: AnimatedOpacity(
          opacity: _slow ? 1 : 0,
          duration: const Duration(milliseconds: 250),
          child: const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      ),
    );
  }
}

/// Owns the per-account subscriptions for as long as someone is signed in.
/// This used to happen inside AuthGate.build, which re-ran the profile write
/// on every rebuild and never unsubscribed on sign-out.
class _SignedInSession extends StatefulWidget {
  final String uid;
  final String? displayName;
  final String? email;
  final String? photoUrl;

  const _SignedInSession({
    super.key,
    required this.uid,
    required this.displayName,
    required this.email,
    required this.photoUrl,
  });

  @override
  State<_SignedInSession> createState() => _SignedInSessionState();
}

class _SignedInSessionState extends State<_SignedInSession> {
  late final LibraryProvider _library;
  late final ListsProvider _lists;
  late final SettingsProvider _settings;
  late final TmdbService _tmdb;
  bool _remindersSynced = false;

  @override
  void initState() {
    super.initState();
    _library = context.read<LibraryProvider>();
    _lists = context.read<ListsProvider>();
    _settings = context.read<SettingsProvider>();
    _tmdb = context.read<TmdbService>();
    _library.watch(widget.uid);
    _lists.watch(widget.uid);
    _library.addListener(_onLibraryChanged);
    unawaited(context
        .read<LinkService>()
        .ensureProfile(
          uid: widget.uid,
          displayName: widget.displayName,
          email: widget.email,
          photoUrl: widget.photoUrl,
        )
        .catchError((Object e) => debugPrint('ensureProfile failed: $e')));
  }

  void _onLibraryChanged() {
    if (_remindersSynced || !_library.isLoaded) return;
    _remindersSynced = true;
    // After the launch has settled, so it doesn't compete with first paint.
    Timer(const Duration(seconds: 5), () {
      if (!mounted) return;
      unawaited(syncEpisodeReminders(
        items: _library.items,
        tmdb: _tmdb,
        enabled: _settings.enableNotifications,
      ));
    });
  }

  @override
  void dispose() {
    _library.removeListener(_onLibraryChanged);
    _library.stop(widget.uid);
    _lists.stop(widget.uid);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const HomeShell();
}
