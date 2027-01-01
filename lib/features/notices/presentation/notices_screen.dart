import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers.dart';
import '../../../core/network/iums_endpoints.dart';
import '../../../design/components/amraust_components.dart';
import '../../../design/components/state_views.dart';
import '../../../design/layout/responsive_layout.dart';
import '../../../design/theme/app_semantic_colors.dart';
import '../../../design/theme/app_typography.dart';
import '../../../design/tokens/app_tokens.dart';
import '../../shared/data/cached_iums_repository.dart';
import '../../shared/domain/models/notice_models.dart';
import 'notice_detail_screen.dart';

/// Flat Amraust Notices screen matching `23-notices` (phone list + tablet
/// split-pane reading view).
class NoticesScreen extends ConsumerStatefulWidget {
  const NoticesScreen({super.key});

  @override
  ConsumerState<NoticesScreen> createState() => _NoticesScreenState();
}

class _NoticesScreenState extends ConsumerState<NoticesScreen> {
  final _searchController = TextEditingController();
  NoticeCategory? _selectedCategory;
  String _query = '';
  String? _selectedNoticeId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(noticesProvider);
      if (state.hasError || (state.hasValue && state.requireValue.isEmpty)) {
        requestForceRefreshScopes(
          ref,
          const <String>[CachedIumsRepository.scopeNotices],
        );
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
    requestForceRefreshScopes(
      ref,
      const <String>[CachedIumsRepository.scopeNotices],
    );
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

  void _openOfficialNotices(BuildContext context) {
    final encoded = Uri.encodeQueryComponent(IumsEndpoints.officialNoticeUrl);
    context.push('/portal?url=$encoded&title=AUST%20Notices');
  }

  void _onNoticeTap(BuildContext context, NoticeItem notice, bool isSplit) {
    ref.read(seenNoticeIdsProvider.notifier).markSeen(<String>[notice.id]);
    if (isSplit) {
      setState(() => _selectedNoticeId = notice.id);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NoticeDetailScreen(notice: notice),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final noticesAsync = ref.watch(noticesProvider);
    final seenIds = ref.watch(seenNoticeIdsProvider);
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final isLargeTablet = context.isLargeTablet;

    final header = Padding(
      padding: EdgeInsets.fromLTRB(
        10,
        isLargeTablet ? 20 : 10,
        12,
        isLargeTablet ? 14 : 10,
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
                    context.go('/home');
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
              'Notices',
              style: AmraustText.pageTitle(
                isTablet: isLargeTablet,
                color: semantic.ink,
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Open aust.edu notices',
            child: Tooltip(
              message: 'Open aust.edu/notice',
              child: InkWell(
                onTap: () => _openOfficialNotices(context),
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: AmraustSizes.touchMin,
                  height: AmraustSizes.touchMin,
                  child: Center(
                    child: AmraustIcon(
                      'open-link',
                      size: 22,
                      color: semantic.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            header,
            Expanded(
              child: noticesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => ErrorStateView(
                  title: 'Could not load notices',
                  message: err.toString(),
                  onRetry: _refresh,
                  showOpenPortalAction: true,
                  onOpenPortal: () => _openOfficialNotices(context),
                ),
                data: (items) {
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

                  NoticeItem? selectedNotice;
                  if (filtered.isNotEmpty) {
                    selectedNotice = filtered.firstWhere(
                      (n) => n.id == _selectedNoticeId,
                      orElse: () => filtered.first,
                    );
                  }

                  final searchField = Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AmraustSpacing.pageSide,
                      0,
                      AmraustSpacing.pageSide,
                      14,
                    ),
                    child: Container(
                      height: 52,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      decoration: BoxDecoration(
                        color: isDark ? semantic.card : semantic.tint,
                        borderRadius: BorderRadius.circular(26),
                      ),
                      child: Row(
                        children: [
                          AmraustIcon(
                            'search',
                            size: 21,
                            color: semantic.action,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              onChanged: (v) =>
                                  setState(() => _query = v.trim()),
                              style: AmraustText.style(
                                size: 17,
                                weight: FontWeight.w400,
                                height: 1.2,
                                color: semantic.ink,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Search notices',
                                hintStyle: AmraustText.style(
                                  size: 17,
                                  weight: FontWeight.w400,
                                  height: 1.2,
                                  color: semantic.inkMuted,
                                ),
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isCollapsed: true,
                                filled: false,
                                contentPadding: EdgeInsets.zero,
                              ),
                            ),
                          ),
                          if (_query.isNotEmpty)
                            Semantics(
                              button: true,
                              label: 'Clear search',
                              child: InkWell(
                                onTap: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                customBorder: const CircleBorder(),
                                child: SizedBox(
                                  width: 36,
                                  height: 36,
                                  child: Center(
                                    child: AmraustIcon(
                                      'close',
                                      size: 20,
                                      color: semantic.inkMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );

                  final filterRow = SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AmraustSpacing.pageSide,
                    ),
                    child: Row(
                      children: [
                        AmraustChip(
                          label: 'All',
                          selected: _selectedCategory == null,
                          onTap: () =>
                              setState(() => _selectedCategory = null),
                        ),
                        const SizedBox(width: 8),
                        for (final category in NoticeCategory.values) ...[
                          AmraustChip(
                            label: switch (category) {
                              NoticeCategory.exam => 'Exam',
                              NoticeCategory.academic => 'Academic',
                              NoticeCategory.admin => 'Admin',
                              NoticeCategory.holiday => 'Holiday',
                            },
                            selected: _selectedCategory == category,
                            onTap: () =>
                                setState(() => _selectedCategory = category),
                          ),
                          if (category != NoticeCategory.values.last)
                            const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  );

                  final listPane = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      searchField,
                      filterRow,
                      Expanded(
                        child: RefreshIndicator(
                          onRefresh: _refresh,
                          child: filtered.isEmpty
                              ? ListView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 36,
                                  ),
                                  children: [
                                    if (items.isEmpty)
                                      EmptyStateView(
                                        icon: Icons.campaign_outlined,
                                        title: 'No notices in the last 14 days',
                                        message:
                                            'Older notices are available on the official AUST website.',
                                        actionLabel: 'View all on aust.edu',
                                        onAction: () =>
                                            _openOfficialNotices(context),
                                      )
                                    else
                                      EmptyStateView(
                                        icon: Icons.search_off_rounded,
                                        title: 'No notices found',
                                        message:
                                            'Pull down to refresh or try another filter.',
                                        actionLabel: 'View all on aust.edu',
                                        onAction: () =>
                                            _openOfficialNotices(context),
                                      ),
                                  ],
                                )
                              : ListView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  padding: const EdgeInsets.only(bottom: 28),
                                  children: [
                                    const AmraustSectionTitle(
                                      title: 'Last 14 days',
                                    ),
                                    for (final notice in filtered)
                                      _NoticeRow(
                                        notice: notice,
                                        isNew: notice.isUnread &&
                                            !seenIds.contains(notice.id.trim()),
                                        isSelected: isLargeTablet &&
                                            selectedNotice?.id == notice.id,
                                        onTap: () => _onNoticeTap(
                                          context,
                                          notice,
                                          isLargeTablet,
                                        ),
                                      ),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        AmraustSpacing.pageSide,
                                        14,
                                        AmraustSpacing.pageSide,
                                        0,
                                      ),
                                      child: AmraustButton(
                                        label: 'Older notices on aust.edu',
                                        iconName: 'open-link',
                                        variant:
                                            AmraustButtonVariant.secondary,
                                        onPressed: () =>
                                            _openOfficialNotices(context),
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ],
                  );

                  if (isLargeTablet) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(0, 0, 20, 24),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: listPane),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                color: semantic.card,
                                borderRadius: BorderRadius.circular(28),
                              ),
                              padding: const EdgeInsets.fromLTRB(
                                28,
                                24,
                                28,
                                26,
                              ),
                              child: selectedNotice == null
                                  ? Center(
                                      child: Text(
                                        'Select a notice to read its summary.',
                                        style: AmraustText.body(
                                          color: semantic.inkMuted,
                                        ),
                                      ),
                                    )
                                  : Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Expanded(
                                          child: SingleChildScrollView(
                                            child: AmraustNoticeDetailView(
                                              notice: selectedNotice,
                                              onDarkCard: isDark,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 20),
                                        AmraustButton(
                                          label: 'Read full notice on aust.edu',
                                          iconName: 'open-link',
                                          variant:
                                              AmraustButtonVariant.secondary,
                                          onDarkSurface: isDark,
                                          onPressed: () => openNoticeOnAustEdu(
                                            context,
                                            selectedNotice!,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  return AdaptiveContent(
                    maxWidth: 640,
                    child: listPane,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoticeRow extends StatelessWidget {
  const _NoticeRow({
    required this.notice,
    required this.isNew,
    required this.isSelected,
    required this.onTap,
  });

  final NoticeItem notice;
  final bool isNew;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final isDark = context.isDarkMode;
    final (day, month) = noticeLeadDateParts(notice);

    final row = Material(
      color: isSelected ? semantic.card : Colors.transparent,
      borderRadius: BorderRadius.circular(AmraustRadii.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AmraustRadii.card),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: isSelected ? 12 : AmraustSpacing.pageSide,
            vertical: 10,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AmraustLeadTile(
                primaryText: day,
                secondaryText: month,
                onDarkCard: isSelected && isDark,
              ),
              const SizedBox(width: AmraustSpacing.rowGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notice.title,
                      style: AmraustText.style(
                        size: 17.5,
                        weight: isNew ? FontWeight.w600 : FontWeight.w500,
                        height: 1.35,
                        color: semantic.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          notice.categoryLabel,
                          style: AmraustText.style(
                            size: 14.5,
                            weight: FontWeight.w400,
                            height: 1.35,
                            color: semantic.inkMuted,
                          ),
                        ),
                        if (isNew)
                          AmraustHighlighterLabel(
                            label: 'New',
                            style: AmraustText.style(
                              size: 14,
                              weight: FontWeight.w700,
                              height: 1.2,
                              color: semantic.onHighlight,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (isSelected) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: row,
      );
    }
    return row;
  }
}
