// Generated for AUST IUMS Admin (edu.aust.unofficial.aust_iums.admin)
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError(
        'DefaultFirebaseOptions have not been configured for web.',
      );
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are only configured for Android.',
        );
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBP6gjBOBJtzRreu2c1Z-7LC021CUhDWVE',
    appId: '1:390353618554:android:248d2e8727a2d77cb41dc3',
    messagingSenderId: '390353618554',
    projectId: 'aust-iums-companion',
    storageBucket: 'aust-iums-companion.firebasestorage.app',
  );
}
