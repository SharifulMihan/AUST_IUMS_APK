import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';

/// Flat Amraust About page matching `47-about`.
class AboutScreen extends ConsumerStatefulWidget {
  const AboutScreen({super.key});

  @override
  ConsumerState<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends ConsumerState<AboutScreen> {
  String? _versionLabel;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final platform = ref.read(appUpdatePlatformProvider);
      if (!platform.isSupported) return;
      final env = await platform.getEnvironment();
      if (!mounted) return;
      final v = env.appVersion;
      setState(() {
        _versionLabel = 'Version ${v.major}.${v.minor}.${v.patch}';
      });
    } catch (_) {
      // Leave version label omitted gracefully if platform metadata fails.
    }
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final isLargeTablet = context.isLargeTablet;
    final deviceWord = context.isTablet ? 'tablet' : 'phone';

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        16,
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
                onTap: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/more');
                  }
                },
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
              'About',
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );

    final hero = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const AmraustAppIcon(size: 112, borderRadius: 27),
        const SizedBox(height: 18),
        Image.asset(
          isDark
              ? 'assets/logo/logo-on-dark.png'
              : 'assets/logo/logo-on-light.png',
          width: 210,
          fit: BoxFit.contain,
          semanticLabel: 'amraust',
        ),
        if (_versionLabel != null) ...[
          const SizedBox(height: 10),
          Text(
            _versionLabel!,
            style: AmraustText.style(
              size: 16,
              weight: FontWeight.w400,
              height: 1.3,
              color: semantic.inkMuted,
            ),
          ),
        ],
      ],
    );

    final nonProfitCallout = AmraustCard(
      key: const Key('about_non_profit_card'),
      color: isDark ? semantic.card : semantic.tint,
      radius: AmraustRadii.card,
      margin: EdgeInsets.zero,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AmraustHighlighterLabel(label: 'Non-profit software'),
          const SizedBox(height: 8),
          Text(
            'amraust is free, non-profit student software built with no ads or commercial intent.',
            style: AmraustText.style(
              size: 15.5,
              weight: FontWeight.w500,
              height: 1.35,
              color: semantic.ink,
            ),
          ),
        ],
      ),
    );

    final facts = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _AboutFactRow(
          iconName: 'users',
          text: 'Made by Terminal 55.',
        ),
        const _AboutFactRow(
          iconName: 'globe',
          text: 'Connects directly to iums.aust.edu and aust.edu over HTTPS.',
        ),
        _AboutFactRow(
          iconName: 'lock',
          text: 'Your personal data stays encrypted on your $deviceWord.',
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
                  28,
                  AmraustSpacing.pageSide,
                  36,
                ),
                child: AdaptiveContent(
                  maxWidth: 540,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: hero),
                      const SizedBox(height: 28),
                      nonProfitCallout,
                      const SizedBox(height: 16),
                      facts,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AboutFactRow extends StatelessWidget {
  const _AboutFactRow({
    required this.iconName,
    required this.text,
  });

  final String iconName;
  final String text;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          AmraustIconTile(iconName: iconName),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: AmraustText.style(
                size: 16.5,
                weight: FontWeight.w500,
                height: 1.35,
                color: semantic.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
