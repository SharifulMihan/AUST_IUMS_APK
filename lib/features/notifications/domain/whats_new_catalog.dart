import 'package:material_ui/material_ui.dart';

import '../../../core/update/app_update_models.dart';

@immutable
class WhatsNewItem {
  const WhatsNewItem({
    required this.iconName,
    required this.title,
    required this.subtitle,
  });

  final String iconName;
  final String title;
  final String subtitle;
}

@immutable
class WhatsNewRelease {
  const WhatsNewRelease({
    required this.version,
    required this.headline,
    required this.items,
  });

  final String version;
  final String headline;
  final List<WhatsNewItem> items;
}

/// Real release highlights shown inside `15-whats-new`.
abstract final class WhatsNewCatalog {
  static WhatsNewRelease forInstalledVersion(String version) {
    final clean = version.trim().isEmpty ? '3.2.0' : version.trim();
    return WhatsNewRelease(
      version: clean,
      headline: 'Your clubs are\nnow in Amraust',
      items: const <WhatsNewItem>[
        WhatsNewItem(
          iconName: 'flag',
          title: 'Club posts',
          subtitle: 'From AUSTPIC, AUSTIDC and AUSTRC',
        ),
        WhatsNewItem(
          iconName: 'bell',
          title: 'Event reminders',
          subtitle: 'An hour before an event starts',
        ),
        WhatsNewItem(
          iconName: 'announcement',
          title: 'Notifications in three sections',
          subtitle: 'AUST, clubs and app updates',
        ),
        WhatsNewItem(
          iconName: 'moon',
          title: 'Black dark mode',
          subtitle: 'Easier on your eyes at night',
        ),
        WhatsNewItem(
          iconName: 'home',
          title: 'A calmer Home',
          subtitle: 'Only what you need today',
        ),
      ],
    );
  }

  static WhatsNewRelease fromRemoteUpdate(AppUpdateInfo update) {
    final v =
        '${update.version.major}.${update.version.minor}.${update.version.patch}';
    final highlights = update.highlights
        .where((line) => line.trim().isNotEmpty)
        .take(6)
        .toList(growable: false);
    if (highlights.isEmpty) {
      return WhatsNewRelease(
        version: v,
        headline: 'Version $v is ready',
        items: const <WhatsNewItem>[
          WhatsNewItem(
            iconName: 'check',
            title: 'Improvements and bug fixes',
            subtitle: 'Tap Update now to install the latest build',
          ),
        ],
      );
    }
    return WhatsNewRelease(
      version: v,
      headline: 'Version $v is ready',
      items: <WhatsNewItem>[
        for (final line in highlights)
          WhatsNewItem(
            iconName: 'check',
            title: line,
            subtitle: 'Included in version $v',
          ),
      ],
    );
  }
}
