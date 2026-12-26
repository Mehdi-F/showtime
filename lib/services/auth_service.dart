import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'native_google_sign_in.dart';

class AuthService {
  final FirebaseAuth _firebaseAuth;
  final NativeGoogleSignIn _native;

  AuthService({FirebaseAuth? firebaseAuth, NativeGoogleSignIn? native})
      : _firebaseAuth = firebaseAuth ?? FirebaseAuth.instance,
        _native = native ?? NativeGoogleSignIn();

  Stream<User?> get authStateChanges => _firebaseAuth.authStateChanges();

  User? get currentUser => _firebaseAuth.currentUser;

  /// Null when the user closed the account window.
  Future<UserCredential?> signInWithGoogle() async {
    if (kIsWeb) return _firebaseAuth.signInWithPopup(GoogleAuthProvider());
    final String? idToken;
    try {
      idToken = await _native.idToken();
    } catch (e) {
      // No Google Play services, or a setup problem: the browser can still
      // work, and it's how the app signed in before.
      debugPrint('Native Google sign-in failed: $e');
      return _firebaseAuth.signInWithProvider(GoogleAuthProvider());
    }
    if (idToken == null) return null;
    return _firebaseAuth.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken));
  }

  Future<void> signOut() async {
    await _firebaseAuth.signOut();
    if (kIsWeb) return;
    try {
      await _native.signOut();
    } catch (e) {
      debugPrint('Could not clear the Google account: $e');
    }
  }

  Future<void> updateDisplayName(String name) async {
    await _firebaseAuth.currentUser?.updateDisplayName(name);
    await _firebaseAuth.currentUser?.reload();
  }
}
