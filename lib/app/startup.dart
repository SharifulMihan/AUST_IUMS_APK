import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/storage/app_preferences.dart';

typedef LocalSession = ({AppPreferences? preferences, String? token});

// Tests and embedded screens can inject an already restored session.
final localSessionProvider = FutureProvider<LocalSession>(
  (ref) => (preferences: null, token: null),
);
final sessionReadyProvider = Provider<bool>(
  (ref) => ref.watch(localSessionProvider).hasValue,
);

// Standalone screens have no engine startup or launch work to wait for.
final firstFrameProvider = Provider<Future<void>?>((ref) => null);
final postLaunchProvider = StateProvider<bool>((ref) => true);

// Only production bootstrapping needs to initialize the native SDK.
final firebaseStartupProvider = FutureProvider<bool>((ref) => true);
final firebaseReadyProvider = Provider<bool>(
  (ref) => ref.watch(firebaseStartupProvider).valueOrNull == true,
);

/// Opt in with --dart-define=STARTUP_TRACE=true. Log only elapsed times.
abstract final class StartupTrace {
  static const enabled = bool.fromEnvironment('STARTUP_TRACE');
  static final _clock = Stopwatch();
  static final _events = <String>{};

  static void start() {
    if (enabled) _clock.start();
  }

  static void mark(String event) {
    if (enabled && _clock.isRunning && _events.add(event)) {
      debugPrint('AmraustStartup $event ${_clock.elapsedMilliseconds}ms');
    }
  }
}
