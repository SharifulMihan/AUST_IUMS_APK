import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/network/iums_endpoints.dart';
import '../../../design/components/app_card.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/domain/models/notice_models.dart';

class NoticesScreen extends ConsumerStatefulWidget {
  const NoticesScreen({super.key});

  @override
  ConsumerState<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends ConsumerState<NoticesScreen> {
  final _searchController = TextEditingController();
  NoticeCategory? _selectedCategory;
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(noticesProvider);
      if (state.hasError || (state.hasValue && state.requireValue.isEmpty)) {
        ref.invalidate(noticesProvider);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(noticesProvider);
    try {
      final items = await ref.read(noticesProvider.future);
      await ref
          .read(seenNoticeIdsProvider.notifier)
          .markSeen(items.map((e) => e.id));
    } catch (_) {
      // ErrorStateView renders the failure while RefreshIndicator finishes cleanly.
    }
  }

  void _markAllVisibleSeen(List<NoticeItem> items) {
    if (items.isEmpty) return;
    final seenIds = ref.read(seenNoticeIdsProvider);
    final hasUnseen = items.any((n) => !seenIds.contains(n.id.trim()));
    if (!hasUnseen) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(seenNoticeIdsProvider.notifier)
          .markSeen(items.map((e) => e.id));
    });
  }

  void _openNoticeSheet(BuildContext context, NoticeItem notice) {
    ref.read(seenNoticeIdsProvider.notifier).markSeen(<String>[notice.id]);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.58,
        minChildSize: 0.36,
        maxChildSize: 0.9,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.xs,
            AppSpacing.lg,
            AppSpacing.xxl,
          ),
          children: [
            Row(
              children: [
                Chip(label: Text(notice.categoryLabel)),
                const SizedBox(width: AppSpacing.xs),
                Text(notice.publishedAtLabel, style: ctx.textTheme.bodySmall),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(notice.title, style: ctx.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.md),
            Text(notice.body, style: ctx.textTheme.bodyLarge),
            if (notice.url != null) ...[
              const SizedBox(height: AppSpacing.lg),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  final encodedUrl = Uri.encodeQueryComponent(notice.url!);
                  final encodedTitle = Uri.encodeQueryComponent('AUST Notice');
                  context.push('/portal?url=$encodedUrl&title=$encodedTitle');
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Read Full Official Notice'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openOfficialNotices(BuildContext context) {
    final encoded = Uri.encodeQueryComponent(IumsEndpoints.officialNoticeUrl);
    context.push('/portal?url=$encoded&title=AUST%20Notices');
  }

  @override
  Widget build(BuildContext context) {
    final noticesAsync = ref.watch(noticesProvider);
    final semantic = context.semantic;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notice Board'),
        actions: [
          IconButton(
            tooltip: 'Refresh notices',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Open aust.edu/notice',
            onPressed: () => _openOfficialNotices(context),
            icon: const Icon(Icons.open_in_browser_rounded),
          ),
        ],
      ),
      body: noticesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          title: 'Could not load notices',
          message: err.toString(),
          onRetry: _refresh,
          onOpenPortal: () => _openOfficialNotices(context),
        ),
        data: (items) {
          _markAllVisibleSeen(items);
          final seenIds = ref.watch(seenNoticeIdsProvider);
          final filtered = items.where((item) {
            if (_selectedCategory != null &&
                item.category != _selectedCategory) {
              return false;
            }
            if (_query.isNotEmpty) {
              final q = _query.toLowerCase();
              return item.title.toLowerCase().contains(q) ||
                  item.summary.toLowerCase().contains(q);
            }
            return true;
          }).toList(growable: false);

          return AdaptiveContent(
            maxWidth: 860,
            child: Column(
              children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.xs,
                  AppSpacing.md,
                  AppSpacing.xs,
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _query = v.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search aust.edu notices...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                  ),
                ),
              ),
              SizedBox(
                height: 52,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                  ),
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _selectedCategory == null,
                      onSelected: (_) =>
                          setState(() => _selectedCategory = null),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    for (final category in NoticeCategory.values) ...[
                      ChoiceChip(
                        label: Text(
                          switch (category) {
                            NoticeCategory.exam => 'Exam',
                            NoticeCategory.academic => 'Academic',
                            NoticeCategory.admin => 'Admin',
                            NoticeCategory.holiday => 'Holiday',
                          },
                        ),
                        selected: _selectedCategory == category,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = category),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: filtered.isEmpty
                      ? ListView(
                          children: [
                            const SizedBox(height: 48),
                            if (items.isEmpty)
                              EmptyStateView(
                                icon: Icons.notifications_off_outlined,
                                title: 'No notices in the last 14 days',
                                message:
                                    'Older notices are available on the official AUST website.',
                                actionLabel: 'View all on aust.edu',
                                onAction: () => _openOfficialNotices(context),
                              )
                            else
                              EmptyStateView(
                                icon: Icons.notifications_off_outlined,
                                title: 'No notices found',
                                message:
                                    'Pull down to refresh or try another filter.',
                                actionLabel: 'View all on aust.edu',
                                onAction: () => _openOfficialNotices(context),
                              ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.md,
                            AppSpacing.xs,
                            AppSpacing.md,
                            AppSpacing.xxl,
                          ),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: AppSpacing.sm),
                          itemBuilder: (context, index) {
                            final notice = filtered[index];
                            return AppCard(
                              onTap: () => _openNoticeSheet(context, notice),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: semantic.subtleSurface,
                                          borderRadius: BorderRadius.circular(
                                            AppRadius.sm,
                                          ),
                                        ),
                                        child: Text(
                                          notice.categoryLabel,
                                          style: context.textTheme.labelSmall
                                              ?.copyWith(
                                            color: context.colors.primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: AppSpacing.xs),
                                      Text(
                                        notice.publishedAtLabel,
                                        style: context.textTheme.bodySmall,
                                      ),
                                      const Spacer(),
                                      if (notice.isUnread &&
                                          !seenIds.contains(notice.id.trim()))
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: context.colors.primary,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: AppSpacing.xs),
                                  Text(
                                    notice.title,
                                    style:
                                        context.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    notice.summary,
                                    style: context.textTheme.bodySmall,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ),
            ],
            ),
          );
        },
      ),
    );
  }
}
