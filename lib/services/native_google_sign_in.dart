import 'package:google_sign_in_android/google_sign_in_android.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

/// Android's own Google account window. Unlike FirebaseAuth's
/// signInWithProvider it never leaves the app for the browser, where Samsung
/// Internet loses the session halfway ("missing initial state").
///
/// Uses the Android implementation directly rather than the google_sign_in
/// package, whose web half would load Google's sign-in script on every visit
/// of the site for nothing: the web build signs in with a Firebase popup.
class NativeGoogleSignIn {
  NativeGoogleSignIn({GoogleSignInPlatform? platform}) : _platform = platform ?? GoogleSignInAndroid();

  // The Firebase project's web client (google-services.json, client_type 3):
  // Firebase only accepts ID tokens issued for it. Not a secret.
  static const _webClientId = '704108506497-0d0ib477n3aifvkdj6du293cqre8bo2f.apps.googleusercontent.com';

  final GoogleSignInPlatform _platform;
  Future<void>? _ready;

  Future<void> _init() => _ready ??= _platform.init(const InitParameters(serverClientId: _webClientId));

  /// The chosen account's ID token, or null if the window was closed.
  /// Throws when the window can't do its job on this phone.
  Future<String?> idToken() async {
    await _init();
    try {
      final result = await _platform.authenticate(const AuthenticateParameters());
      final token = result.authenticationTokens.idToken;
      if (token == null) {
        throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.unknownError,
          description: 'No ID token returned',
        );
      }
      return token;
    } on GoogleSignInException catch (e) {
      // Android also reports "canceled" when an account was chosen but this
      // app's signature isn't declared in Firebase ("[16] Account reauth
      // failed"); that one isn't the user's doing and must not be swallowed.
      final reason = (e.description ?? '').toLowerCase();
      final setupProblem = reason.contains('reauth') ||
          (RegExp(r'\[\d+\]').hasMatch(reason) && !reason.contains('cancel'));
      if (e.code == GoogleSignInExceptionCode.canceled && !setupProblem) return null;
      rethrow;
    }
  }

  /// Forgets the account, so the next sign-in asks again.
  Future<void> signOut() async {
    await _init();
    await _platform.signOut(const SignOutParams());
  }
}
