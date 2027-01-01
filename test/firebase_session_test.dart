import 'package:aust_iums/core/identity/firebase_session.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

class _User extends Fake implements User {}

class _Credential extends Fake implements UserCredential {
  @override
  final user = _User();
}

class _Auth extends Fake implements FirebaseAuth {
  int attempts = 0;

  @override
  User? get currentUser => null;

  @override
  Future<UserCredential> signInAnonymously() async {
    if (++attempts == 1) {
      throw FirebaseAuthException(code: 'network-request-failed');
    }
    return _Credential();
  }
}

void main() {
  test(
    'anonymous sign-in can retry and shares only concurrent attempts',
    () async {
      final auth = _Auth();
      const deadline = Duration(seconds: 2);
      await expectLater(
        ensureFirebaseUser(auth).timeout(deadline),
        throwsA(isA<FirebaseAuthException>()),
      );
      final users = await Future.wait([
        ensureFirebaseUser(auth),
        ensureFirebaseUser(auth),
      ]).timeout(deadline);
      expect(users.first, isA<User>());
      expect(users.last, same(users.first));
      expect(auth.attempts, 2);
      expect(
        await ensureFirebaseUser(auth).timeout(deadline),
        isNot(same(users.first)),
      );
      expect(auth.attempts, 3);
    },
  );
}
