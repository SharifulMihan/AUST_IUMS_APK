import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/admin_models.dart';
import '../providers/admin_providers.dart';
import '../theme/admin_theme.dart';

class StudentsDashboardScreen extends ConsumerStatefulWidget {
  const StudentsDashboardScreen({super.key});

  @override
  ConsumerState<StudentsDashboardScreen> createState() =>
      _StudentsDashboardScreenState();
}

class _StudentsDashboardScreenState
    extends ConsumerState<StudentsDashboardScreen> {
  String _sectionQuery = '';

  @override
  Widget build(BuildContext context) {
    final usersAsync = ref.watch(usersStreamProvider);
    final stats = ref.watch(studentStatsProvider);
    final activeReported = ref.watch(activeReportedCountProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final gradient =
        isDark ? AdminPalette.headerGradientDark : AdminPalette.headerGradientLight;

    final filteredSections = stats.sectionSummaries.where((s) {
      final q = _sectionQuery.trim().toLowerCase();
      if (q.isEmpty) return true;
      final fmt = SectionKeyHelper.formatDisplay(s.sectionKey);
      return s.sectionKey.contains(q) ||
          fmt.label.toLowerCase().contains(q) ||
          fmt.term.toLowerCase().contains(q);
    }).toList(growable: false);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(usersStreamProvider);
        ref.invalidate(quizzesStreamProvider);
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: gradient,
              ),
              borderRadius: BorderRadius.circular(22),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AdminPalette.emeraldGlow.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AdminPalette.accentMint.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 8, color: AdminPalette.accentMint),
                          SizedBox(width: 6),
                          Text(
                            'Anonymous Live Stats',
                            style: TextStyle(
                              color: AdminPalette.accentMint,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    if (usersAsync.isLoading)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white70,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  '${stats.loggedInCount}',
                  style: AdminTheme.tabular(
                    const TextStyle(
                      color: Colors.white,
                      fontSize: 42,
                      fontWeight: FontWeight.w700,
                      height: 1.05,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Students logged in right now',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    _HeaderMetric(label: 'Active 24h', value: '${stats.active24hCount}'),
                    _HeaderMetric(label: 'Active 7d', value: '${stats.active7dCount}'),
                    _HeaderMetric(label: 'Total Devices', value: '${stats.totalDevices}'),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _HeaderPill(
                      icon: Icons.logout_rounded,
                      label: '${stats.signedOutCount} signed out',
                    ),
                    _HeaderPill(
                      icon: Icons.history_rounded,
                      label: '${stats.legacyCount} legacy',
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (usersAsync.hasError) ...[
            const SizedBox(height: 12),
            Card(
              color: context.semantic.dangerContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'Error loading students: ${usersAsync.error}',
                  style: TextStyle(color: context.semantic.danger, fontSize: 13),
                ),
              ),
            ),
          ],
          if (activeReported > 0) ...[
            const SizedBox(height: 14),
            Card(
              color: context.semantic.warningContainer,
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () => ref.read(selectedTabProvider.notifier).state = 2,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    children: [
                      Icon(Icons.flag_rounded, color: context.semantic.warning),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '$activeReported active quiz${activeReported == 1 ? '' : 'zes'} reported by students',
                          style: TextStyle(
                            color: context.semantic.warning,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: context.semantic.warning,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  'By Section (${stats.sectionSummaries.length})',
                  style: context.textTheme.titleMedium,
                ),
              ),
              Text(
                'Tap for quizzes',
                style: context.textTheme.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            decoration: const InputDecoration(
              hintText: 'Search section (e.g. CSE, 2-1)',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onChanged: (v) => setState(() => _sectionQuery = v),
          ),
          const SizedBox(height: 12),
          if (filteredSections.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Center(
                  child: Text(
                    stats.totalDevices == 0
                        ? 'No student devices recorded yet.\nUpdated student APKs will appear automatically when opened.'
                        : 'No sections match "$_sectionQuery".',
                    textAlign: TextAlign.center,
                    style: context.textTheme.bodySmall,
                  ),
                ),
              ),
            )
          else
            Card(
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filteredSections.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (ctx, i) {
                  final s = filteredSections[i];
                  final fmt = SectionKeyHelper.formatDisplay(s.sectionKey);
                  return ListTile(
                    onTap: () {
                      ref.read(quizSectionFilterProvider.notifier).state = s.sectionKey;
                      ref.read(selectedTabProvider.notifier).state = 1;
                    },
                    title: Text(
                      fmt.label,
                      style: ctx.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      s.active24h > 0
                          ? '${s.total} total · ${s.active24h} today'
                          : '${s.total} total',
                      style: AdminTheme.tabular(ctx.textTheme.bodySmall!),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: s.loggedIn > 0
                            ? ctx.semantic.successContainer
                            : ctx.semantic.subtleSurface,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${s.loggedIn} online',
                        style: AdminTheme.tabular(
                          TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: s.loggedIn > 0
                                ? ctx.semantic.success
                                : ctx.textTheme.bodySmall?.color,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          if (stats.versionCounts.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('App Versions', style: context.textTheme.titleMedium),
            const SizedBox(height: 10),
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final entry in stats.versionCounts)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.android_rounded, size: 20),
                        title: Text(entry.key),
                        trailing: Text(
                          '${entry.value}',
                          style: AdminTheme.tabular(
                            context.textTheme.titleSmall!,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            'Note: Only counts anonymous device sessions (no student ID, name, or email). '
            'Devices on older APKs appear as "legacy" until updated.',
            style: context.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _HeaderMetric extends StatelessWidget {
  const _HeaderMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: AdminTheme.tabular(
              const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.72),
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white.withValues(alpha: 0.85)),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.9),
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
