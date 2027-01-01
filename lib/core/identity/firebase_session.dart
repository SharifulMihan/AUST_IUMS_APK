import 'package:firebase_auth/firebase_auth.dart';

/// Share only concurrent attempts. Never retain a user across sign-out.
final _pending = <FirebaseAuth, Future<User?>>{};

Future<User?> ensureFirebaseUser(FirebaseAuth auth) {
  final user = auth.currentUser;
  if (user != null) return Future.value(user);
  return _pending[auth] ??= auth
      .signInAnonymously()
      .then((credential) => credential.user)
      .whenComplete(() {
        // Returning remove's value would make this future await itself.
        _pending.remove(auth);
      });
}
