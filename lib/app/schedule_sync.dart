import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/identity/section_key.dart';
import '../core/remote_config/data_manifest_service.dart';
import '../features/bus/data/bus_reminders.dart';
import 'providers.dart';

/// All entry points publish the same revision so a manual refresh on one
/// screen also updates the other screens, reminders and the active term.
Future<DataRefreshResult> syncSchedules(
  BuildContext context,
  WidgetRef ref, {
  bool force = true,
  String? currentAppVersion,
  bool reconcileAlarms = false,
}) async {
  final service = ref.read(dataManifestServiceProvider);
  final result = await service.refresh(
    force: force,
    currentAppVersion: currentAppVersion,
  );
  if (!context.mounted) return result;
  final manifest = result.manifest;
  if (manifest != null) {
    final term = SectionKey.normalizeTermId(manifest.currentTermId);
    ref.read(currentTermIdProvider.notifier).state = term;
    ref.read(syncWindowsProvider.notifier).state = manifest.syncWindows;
    await ref.read(appPreferencesProvider)?.setCachedCurrentTermId(term);
  }
  if (!context.mounted) return result;
  if (result.updatedKeys.contains(DataManifestService.keyRoutine)) {
    await refreshPublishedRoutine(context, ref);
  }
  if (!context.mounted) return result;
  if (result.updatedKeys.isNotEmpty) {
    ref.read(remoteDataRevisionProvider.notifier).state++;
  }
  if (manifest != null &&
      (reconcileAlarms ||
          result.updatedKeys.contains(DataManifestService.keyBus))) {
    final store = ref.read(busReminderStoreProvider);
    try {
      await store.reconcile(await service.loadBusTimetable());
    } on FormatException {
      // Leave alarms alone while offline if the timetable needs repair.
    }
  }
  return result;
}

/// Never fall back to a student snapshot from a superseded release.
/// Other datasets can update without restarting the Today card.
Future<void> refreshPublishedRoutine(BuildContext context, WidgetRef ref) async {
  await ref.read(snapshotCacheProvider).clearRoutine();
  if (!context.mounted) return;
  ref.read(routineCatalogServiceProvider).clearMemoryCache();
  ref.invalidate(routineCatalogProvider);
  ref.invalidate(routineProvider);
}
