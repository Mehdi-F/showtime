import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../services/auth_service.dart';

class AuthProvider extends ChangeNotifier {
  final AuthService _authService;
  late final StreamSubscription<User?> _subscription;
  User? _user;
  bool _restoring;

  AuthProvider(this._authService)
      : _user = _authService.currentUser,
        // On Android the signed-in user is known synchronously; on the web
        // Firebase restores the session from IndexedDB a moment later. Until
        // then we don't know yet — which is different from "signed out" and
        // used to flash the login screen on every launch.
        _restoring = _authService.currentUser == null {
    _subscription = _authService.authStateChanges.listen((user) {
      _user = user;
      _restoring = false;
      notifyListeners();
    });
  }

  User? get user => _user;

  /// True while the previous session is still being restored at launch.
  bool get isRestoring => _restoring;

  Future<void> signInWithGoogle() => _authService.signInWithGoogle();

  Future<void> signOut() => _authService.signOut();

  Future<void> updateDisplayName(String name) async {
    await _authService.updateDisplayName(name);
    _user = _authService.currentUser;
    notifyListeners();
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
