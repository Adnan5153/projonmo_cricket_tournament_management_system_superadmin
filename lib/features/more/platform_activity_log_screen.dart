import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_domain/pcl_domain.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

enum _AuditFilter { all, tournaments, adminsPerms, scoreEdits, matches }

/// Stitch screen: `platform_activity_log`.
class PlatformActivityLogScreen extends ConsumerStatefulWidget {
  const PlatformActivityLogScreen({super.key});

  @override
  ConsumerState<PlatformActivityLogScreen> createState() =>
      _PlatformActivityLogScreenState();
}

class _PlatformActivityLogScreenState
    extends ConsumerState<PlatformActivityLogScreen> {
  static const int _pageLimit = 30;
  static const _tournamentActions = <String>{
    'TOURNAMENT_CREATED',
    'TOURNAMENT_UPDATED',
    'TOURNAMENT_STATUS_UPDATED',
    'MANUAL_QUALIFICATION_UPDATED',
  };
  static const _adminPermActions = <String>{
    'ADMIN_CREATED',
    'ADMIN_STATUS_UPDATED',
    'TOURNAMENT_PERMISSIONS_UPDATED',
    'SUPER_ADMIN_BOOTSTRAPPED',
    'REFRESH_TOKEN_REUSE_DETECTED',
  };
  static const _scoreEditActions = <String>{
    'DELIVERY_CORRECTED',
    'MANUAL_SCORE_ADJUSTED',
  };
  static const _matchActions = <String>{
    'MATCH_STARTED',
    'MATCH_FINALIZED',
    'BROADCAST_STATUS_UPDATED',
    'INNINGS_STARTED',
    'SUPER_OVER_STARTED',
  };

  _AuditFilter _filter = _AuditFilter.all;
  final List<AuditEventSummary> _extraItems = [];
  int _nextPage = 2;
  bool _hasMore = true;
  bool _loadingMore = false;
  String? _loadMoreError;

  bool _matchesFilter(AuditEventSummary ev) {
    final action = ev.action.toUpperCase();
    return switch (_filter) {
      _AuditFilter.all => true,
      _AuditFilter.tournaments => _tournamentActions.contains(action),
      _AuditFilter.adminsPerms => _adminPermActions.contains(action),
      _AuditFilter.scoreEdits => _scoreEditActions.contains(action),
      _AuditFilter.matches =>
        _matchActions.contains(action) ||
            action.startsWith('MATCH_') ||
            action.startsWith('BROADCAST_'),
    };
  }

  Future<void> _refresh() async {
    setState(() {
      _extraItems.clear();
      _nextPage = 2;
      _hasMore = true;
      _loadMoreError = null;
    });
    ref.invalidate(auditProvider);
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) return;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final page = await ref
          .read(apiClientProvider)
          .listAuditEventsPage(page: _nextPage, limit: _pageLimit);
      if (!mounted) return;
      setState(() {
        _extraItems.addAll(page.items);
        _nextPage++;
        _hasMore = page.hasMore;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _loadMoreError = e.toString();
      });
    }
  }

  String _formatTimestamp(DateTime dt) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = dt.toLocal();
    final month = months[(local.month - 1).clamp(0, 11)];
    final day = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$month $day, $hh:$mm';
  }

  String _humanAction(String raw) {
    return raw.replaceAll('_', ' ').toUpperCase();
  }

  ({Color bg, Color fg}) _badgeColors(BuildContext context, String rawAction) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final action = rawAction.toUpperCase();

    if (action.contains('SUSPEND') ||
        action.contains('DEACTIVAT') ||
        action.contains('REUSE_DETECTED') ||
        action.contains('ABANDON') ||
        action.contains('CANCEL')) {
      return (bg: scheme.errorContainer, fg: scheme.onErrorContainer);
    }
    if (_scoreEditActions.contains(action)) {
      return (
        bg: isDark
            ? PclColors.darkSecondaryContainer
            : PclColors.lightWarningContainer,
        fg: isDark ? PclColors.warning : PclColors.lightOnWarningContainer,
      );
    }
    if (action.contains('CREATED') ||
        action.contains('FINALIZED') ||
        action.contains('PERMISSIONS')) {
      return (bg: scheme.primaryContainer, fg: scheme.onPrimaryContainer);
    }
    return (bg: scheme.secondaryContainer, fg: scheme.onSecondaryContainer);
  }

  String _filterLabel(PclStrings s, _AuditFilter f) => switch (f) {
        _AuditFilter.all => s.filterAllEvents,
        _AuditFilter.tournaments => s.filterTournaments,
        _AuditFilter.adminsPerms => s.filterAdminsPerms,
        _AuditFilter.scoreEdits => s.filterScoreEdits,
        _AuditFilter.matches => s.filterMatches,
      };

  @override
  Widget build(BuildContext context) {
    final s = PclStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = isDark ? PclColors.primaryGreen : PclColors.primary40;
    final auditAsync = ref.watch(auditProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.activityLogs,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              s.immutableAuditTrail,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: PclSpacing.pageMargin),
            child: InkWell(
              borderRadius: BorderRadius.circular(PclRadii.full),
              onTap: _refresh,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark
                      ? PclColors.darkSurfaceContainerHigh
                      : PclColors.lightSurfaceContainer,
                  borderRadius: BorderRadius.circular(PclRadii.full),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: PclColors.primaryGreen,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      s.liveBadge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
        ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: PclSpacing.pageMargin,
                vertical: 10,
              ),
              children: _AuditFilter.values.map((f) {
                final selected = _filter == f;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(PclRadii.full),
                    onTap: () => setState(() => _filter = f),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected ? PclColors.primaryGreen : scheme.surface,
                        borderRadius: BorderRadius.circular(PclRadii.full),
                        border: selected
                            ? null
                            : Border.all(color: scheme.outlineVariant),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _filterLabel(s, f),
                        style: TextStyle(
                          color: selected
                              ? PclColors.darkBackground
                              : scheme.onSurface,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: auditAsync.when(
                loading: () => ListView(
                  padding: const EdgeInsets.all(PclSpacing.pageMargin),
                  children: const [
                    PclSkeletonCard(height: 112, structured: true),
                    SizedBox(height: PclSpacing.sm),
                    PclSkeletonCard(height: 112, structured: true),
                    SizedBox(height: PclSpacing.sm),
                    PclSkeletonCard(height: 112, structured: true),
                  ],
                ),
                error: (e, _) => ListView(
                  padding: const EdgeInsets.all(PclSpacing.pageMargin),
                  children: [
                    PclErrorBanner(
                      message: e.toString(),
                      retryLabel: s.retry,
                      onRetry: _refresh,
                    ),
                  ],
                ),
                data: (firstPageItems) {
                  final byId = <String, AuditEventSummary>{
                    for (final item in firstPageItems) item.id: item,
                    for (final item in _extraItems) item.id: item,
                  };
                  final allItems = byId.values.toList(growable: false);
                  final filtered =
                      allItems.where(_matchesFilter).toList(growable: false);
                  final canLoadMore = _hasMore &&
                      (firstPageItems.length >= _pageLimit ||
                          _extraItems.isNotEmpty);

                  if (filtered.isEmpty) {
                    return ListView(
                      padding: const EdgeInsets.all(PclSpacing.pageMargin),
                      children: [
                        const SizedBox(height: PclSpacing.xl),
                        PclEmptyState(
                          icon: Icons.history_toggle_off_rounded,
                          title: s.activityLogs,
                          message: s.noActivity,
                          actionLabel:
                              _filter != _AuditFilter.all ? s.clearFilters : null,
                          onAction: _filter != _AuditFilter.all
                              ? () => setState(() => _filter = _AuditFilter.all)
                              : null,
                        ),
                      ],
                    );
                  }

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(
                      PclSpacing.pageMargin,
                      PclSpacing.xs,
                      PclSpacing.pageMargin,
                      PclSpacing.xl,
                    ),
                    itemCount: filtered.length + (canLoadMore ? 1 : 0),
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: PclSpacing.sm),
                    itemBuilder: (_, idx) {
                      if (idx >= filtered.length) {
                        return Column(
                          children: [
                            if (_loadMoreError != null) ...[
                              PclErrorBanner(
                                message: _loadMoreError!,
                                retryLabel: s.retry,
                                onRetry: _loadMore,
                              ),
                              const SizedBox(height: PclSpacing.sm),
                            ],
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton(
                                onPressed: _loadingMore ? null : _loadMore,
                                child: _loadingMore
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(s.loadMore),
                              ),
                            ),
                          ],
                        );
                      }

                      final ev = filtered[idx];
                      final badge = _badgeColors(context, ev.action);
                      final detailText = (ev.reason != null &&
                              ev.reason!.trim().isNotEmpty)
                          ? ev.reason!
                          : '${ev.entityType} · ${_humanAction(ev.action)}';

                      return Container(
                        padding: const EdgeInsets.all(PclSpacing.md),
                        decoration: BoxDecoration(
                          color: scheme.surface,
                          borderRadius: BorderRadius.circular(PclRadii.lg),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Flexible(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: badge.bg,
                                      borderRadius:
                                          BorderRadius.circular(PclRadii.full),
                                    ),
                                    child: Text(
                                      _humanAction(ev.action),
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: badge.fg,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: PclSpacing.sm),
                                Text(
                                  _formatTimestamp(ev.occurredAt),
                                  style: PclTheme.tabular(
                                    TextStyle(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              ev.actorName ?? 'System',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              detailText,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${ev.entityType} · ${ev.entityId}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: accentColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
