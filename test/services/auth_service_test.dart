import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';
import 'package:showtime/services/auth_service.dart';
import 'package:showtime/services/native_google_sign_in.dart';

class _FakeCredential implements UserCredential {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFirebaseAuth implements FirebaseAuth {
  final calls = <String>[];

  @override
  Future<UserCredential> signInWithProvider(AuthProvider provider) async {
    calls.add('browser');
    return _FakeCredential();
  }

  @override
  Future<UserCredential> signInWithCredential(AuthCredential credential) async {
    calls.add('token ${(credential as OAuthCredential).idToken}');
    return _FakeCredential();
  }

  @override
  Future<void> signOut() async => calls.add('signOut');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWindow extends GoogleSignInPlatform {
  final Object answer; // an ID token, or the exception to throw
  int inits = 0;
  bool signedOut = false;

  _FakeWindow(this.answer);

  @override
  Future<void> init(InitParameters params) async {
    inits++;
    expect(params.serverClientId, endsWith('.apps.googleusercontent.com'));
  }

  @override
  Future<AuthenticationResults> authenticate(AuthenticateParameters params) async {
    final a = answer;
    if (a is! String) throw a;
    return AuthenticationResults(
      user: const GoogleSignInUserData(email: 'mehdi@example.com', id: '1'),
      authenticationTokens: AuthenticationTokenData(idToken: a),
    );
  }

  @override
  Future<void> signOut(SignOutParams params) async => signedOut = true;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeFirebaseAuth firebase;
  setUp(() => firebase = _FakeFirebaseAuth());

  AuthService service(_FakeWindow window) =>
      AuthService(firebaseAuth: firebase, native: NativeGoogleSignIn(platform: window));

  test('signs in with the account chosen in the window, without the browser', () async {
    final window = _FakeWindow('abc');
    final auth = service(window);
    expect(await auth.signInWithGoogle(), isNotNull);
    await auth.signInWithGoogle();
    expect(firebase.calls, ['token abc', 'token abc']);
    expect(window.inits, 1);
  });

  for (final reason in [null, 'activity is cancelled by the user.', '[16] Cancelled by user.']) {
    test('closing the window does nothing ($reason)', () async {
      final window = _FakeWindow(GoogleSignInException(
        code: GoogleSignInExceptionCode.canceled,
        description: reason,
      ));
      expect(await service(window).signInWithGoogle(), isNull);
      expect(firebase.calls, isEmpty);
    });
  }

  test('a setup problem reported as "canceled" falls back to the browser', () async {
    final window = _FakeWindow(const GoogleSignInException(
      code: GoogleSignInExceptionCode.canceled,
      description: '[16] Account reauth failed.',
    ));
    await service(window).signInWithGoogle();
    expect(firebase.calls, ['browser']);
  });

  test('a phone without the Google window falls back to the browser', () async {
    final window = _FakeWindow(const GoogleSignInException(code: GoogleSignInExceptionCode.uiUnavailable));
    await service(window).signInWithGoogle();
    expect(firebase.calls, ['browser']);
  });

  test('signing out also forgets the Google account', () async {
    final window = _FakeWindow('abc');
    await service(window).signOut();
    expect(firebase.calls, ['signOut']);
    expect(window.signedOut, isTrue);
  });
}
