import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../update/presentation/app_update_sheet.dart';
import '../domain/whats_new_catalog.dart';
import 'notifications_providers.dart';

/// One-time "What is new" release notes page (`15-whats-new`).
class WhatsNewScreen extends ConsumerStatefulWidget {
  const WhatsNewScreen({super.key});

  @override
  ConsumerState<WhatsNewScreen> createState() => _WhatsNewScreenState();
}

class _WhatsNewScreenState extends ConsumerState<WhatsNewScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final versionKey = ref.read(activeWhatsNewVersionKeyProvider);
      unawaited(
        ref.read(seenWhatsNewVersionProvider.notifier).markSeen(versionKey),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isLargeTablet = context.isLargeTablet;
    final availableUpdate = ref.watch(availableAppUpdateProvider);
    final installedVersion =
        ref.watch(installedAppVersionProvider).valueOrNull ?? '3.2.0';
    final release = availableUpdate != null
        ? WhatsNewCatalog.fromRemoteUpdate(availableUpdate)
        : WhatsNewCatalog.forInstalledVersion(installedVersion);

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        AmraustSpacing.pageSide,
        10,
      ),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back',
            child: Tooltip(
              message: 'Back',
              child: InkWell(
                onTap: () => Navigator.of(context).maybePop(),
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: AmraustSizes.touchMin,
                  height: AmraustSizes.touchMin,
                  child: Center(
                    child: AmraustIcon('back', size: 24, color: semantic.ink),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              'What is new',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    final hero = Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: semantic.fill,
        borderRadius: BorderRadius.circular(AmraustRadii.hero),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AmraustAppIcon(size: 52, borderRadius: 14),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  'Version ${release.version}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AmraustText.style(
                    size: 16,
                    weight: FontWeight.w600,
                    height: 1.3,
                    color: semantic.onFillMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            release.headline,
            style: AmraustText.style(
              size: 32,
              weight: FontWeight.w800,
              width: 86,
              height: 1.12,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );

    final listSection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AmraustSectionTitle(
          title: 'In this version',
          topPadding: 0,
          horizontalPadding: 0,
        ),
        for (final item in release.items)
          AmraustRow(
            padding: const EdgeInsets.symmetric(vertical: 9),
            leading: AmraustIconTile(iconName: item.iconName),
            title: item.title,
            subtitle: item.subtitle,
          ),
      ],
    );

    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AmraustButton(
          label: availableUpdate != null ? 'Update now' : 'Done',
          iconName: availableUpdate != null ? 'download' : null,
          onPressed: () {
            if (availableUpdate != null) {
              unawaited(
                showAppUpdateSheet(
                  context: context,
                  service: ref.read(appUpdateServiceProvider),
                  update: availableUpdate,
                ),
              );
            } else {
              Navigator.of(context).maybePop();
            }
          },
        ),
        const SizedBox(height: 6),
        AmraustButton(
          label: 'Tell the developers what you think',
          variant: AmraustButtonVariant.text,
          onPressed: () => context.push('/feedback'),
        ),
      ],
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            header,
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AmraustSpacing.pageSide,
                  8,
                  AmraustSpacing.pageSide,
                  20,
                ),
                child: isLargeTablet
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: hero),
                          const SizedBox(width: 28),
                          Expanded(child: listSection),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          hero,
                          const SizedBox(height: 24),
                          listSection,
                        ],
                      ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AmraustSpacing.pageSide,
                10,
                AmraustSpacing.pageSide,
                20,
              ),
              child: isLargeTablet
                  ? Align(
                      alignment: Alignment.centerLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 420),
                        child: actions,
                      ),
                    )
                  : actions,
            ),
          ],
        ),
      ),
    );
  }
}
