import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_domain/pcl_domain.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

/// Stitch screen: `super_admin_dashboard`.
class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  String _formatCount(int n) {
    final s = n.toString();
    if (s.length <= 3) return s;
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  String _formatRelativeTime(DateTime occurredAt) {
    final diff = DateTime.now().difference(occurredAt);
    if (diff.isNegative || diff.inMinutes < 1) return 'now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  String _humanAction(String raw) {
    return raw
        .toLowerCase()
        .split('_')
        .where((p) => p.isNotEmpty)
        .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = PclStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accentColor = isDark ? PclColors.primaryGreen : PclColors.primary40;

    final tournamentsAsync = ref.watch(tournamentsProvider);
    final adminsAsync = ref.watch(adminsProvider);
    final auditAsync = ref.watch(auditProvider);
    final metricsAsync = ref.watch(platformMetricsProvider);

    final tournaments = tournamentsAsync.valueOrNull ?? const <TournamentSummary>[];
    final ongoingCount =
        tournaments.where((t) => t.status == TournamentStatus.ongoing).length;
    final admins = adminsAsync.valueOrNull ?? const <AdminSummary>[];
    final metrics = metricsAsync.valueOrNull ??
        PlatformMetrics(
          totalTeams: tournaments.fold(0, (acc, t) => acc + t.teamCount),
          totalMatches: tournaments.fold(0, (acc, t) => acc + t.matchCount),
        );

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(tournamentsProvider);
        ref.invalidate(adminsProvider);
        ref.invalidate(auditProvider);
        ref.invalidate(platformMetricsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(PclSpacing.pageMargin),
        children: [
          if (tournamentsAsync.hasError) ...[
            PclErrorBanner(
              message: tournamentsAsync.error.toString(),
              retryLabel: s.retry,
              onRetry: () => ref.invalidate(tournamentsProvider),
            ),
            const SizedBox(height: PclSpacing.md),
          ],
          // Live Platform Highlight Banner
          Container(
            padding: const EdgeInsets.all(PclSpacing.md),
            decoration: BoxDecoration(
              color: PclColors.deepNavy,
              borderRadius: BorderRadius.circular(PclRadii.lg),
              border: Border.all(color: PclColors.darkOutlineVariant),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          borderRadius: BorderRadius.circular(PclRadii.full),
                        ),
                        child: Text(
                          s.liveNow,
                          style: TextStyle(
                            color: scheme.onErrorContainer,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${metrics.liveMatches} ${s.liveMatchesLabel}',
                        style: PclTheme.tabular(
                          const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$ongoingCount ${s.acrossActiveTournaments}',
                        style: const TextStyle(
                          color: PclColors.darkOnSurfaceVariant,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: PclSpacing.sm),
                FilledButton(
                  onPressed: () => context.go('/tournaments'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                  child: Text(s.viewAll),
                ),
              ],
            ),
          ),
          const SizedBox(height: PclSpacing.md),

          // 6-Card KPI Grid (2 columns)
          Row(
            children: [
              Expanded(
                child: PclStatCard(
                  label: s.totalTournaments,
                  value: _formatCount(tournaments.length),
                  icon: Icons.emoji_events_rounded,
                  onTap: () => context.go('/tournaments'),
                ),
              ),
              const SizedBox(width: PclSpacing.sm),
              Expanded(
                child: PclStatCard(
                  label: s.activeTournaments,
                  value: _formatCount(ongoingCount),
                  icon: Icons.bolt_rounded,
                  accent: accentColor,
                  valueColor: accentColor,
                  onTap: () => context.go('/tournaments'),
                ),
              ),
            ],
          ),
          const SizedBox(height: PclSpacing.sm),
          Row(
            children: [
              Expanded(
                child: PclStatCard(
                  label: s.administrators,
                  value: _formatCount(admins.length),
                  icon: Icons.admin_panel_settings_rounded,
                  accent: PclColors.warning,
                  onTap: () => context.go('/admins'),
                ),
              ),
              const SizedBox(width: PclSpacing.sm),
              Expanded(
                child: PclStatCard(
                  label: s.totalTeams,
                  value: _formatCount(metrics.totalTeams),
                  icon: Icons.groups_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: PclSpacing.sm),
          Row(
            children: [
              Expanded(
                child: PclStatCard(
                  label: s.totalPlayers,
                  value: _formatCount(metrics.totalPlayers),
                  icon: Icons.person_rounded,
                ),
              ),
              const SizedBox(width: PclSpacing.sm),
              Expanded(
                child: PclStatCard(
                  label: s.totalMatches,
                  value: _formatCount(metrics.totalMatches),
                  icon: Icons.sports_cricket_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: PclSpacing.lg),

          // Platform Controls 2x2
          Text(
            s.platformControls,
            style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: PclSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _PlatformControlTile(
                  icon: Icons.emoji_events_outlined,
                  label: s.createTournament,
                  accentColor: accentColor,
                  onTap: () => context.push('/tournaments/new'),
                ),
              ),
              const SizedBox(width: PclSpacing.sm),
              Expanded(
                child: _PlatformControlTile(
                  icon: Icons.admin_panel_settings_outlined,
                  label: s.managePermissions,
                  accentColor: accentColor,
                  onTap: () => context.push('/permissions'),
                ),
              ),
            ],
          ),
          const SizedBox(height: PclSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _PlatformControlTile(
                  icon: Icons.group_outlined,
                  label: s.manageAdmins,
                  accentColor: accentColor,
                  onTap: () => context.go('/admins'),
                ),
              ),
              const SizedBox(width: PclSpacing.sm),
              Expanded(
                child: _PlatformControlTile(
                  icon: Icons.sports_cricket_outlined,
                  label: s.allTournaments,
                  accentColor: accentColor,
                  onTap: () => context.go('/tournaments'),
                ),
              ),
            ],
          ),
          const SizedBox(height: PclSpacing.lg),

          // Recent Platform Activity
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                s.recentPlatformActivity,
                style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              TextButton(
                onPressed: () => context.push('/activity-log'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                child: Text(
                  s.fullLog,
                  style: TextStyle(
                    decoration: TextDecoration.underline,
                    decorationColor: accentColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: PclSpacing.xs),
          auditAsync.when(
            loading: () => const Column(
              children: [
                PclSkeletonCard(height: 64),
                SizedBox(height: PclSpacing.sm),
                PclSkeletonCard(height: 64),
                SizedBox(height: PclSpacing.sm),
                PclSkeletonCard(height: 64),
              ],
            ),
            error: (e, _) => PclErrorBanner(
              message: e.toString(),
              retryLabel: s.retry,
              onRetry: () => ref.invalidate(auditProvider),
            ),
            data: (items) {
              if (items.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(PclSpacing.lg),
                    child: Text(
                      s.noActivity,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
              }
              final recent = items.take(5).toList(growable: false);
              return Container(
                decoration: BoxDecoration(
                  color: scheme.surface,
                  borderRadius: BorderRadius.circular(PclRadii.md),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < recent.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: scheme.outlineVariant),
                      InkWell(
                        onTap: () => context.push('/activity-log'),
                        child: Padding(
                          padding: const EdgeInsets.all(PclSpacing.md),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${recent[i].actorName ?? 'System'} · ${_humanAction(recent[i].action)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelMedium?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${recent[i].entityType} · ${recent[i].reason ?? recent[i].entityId}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: PclSpacing.sm),
                              Text(
                                _formatRelativeTime(recent[i].occurredAt),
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
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PlatformControlTile extends StatelessWidget {
  const _PlatformControlTile({
    required this.icon,
    required this.label,
    required this.accentColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(PclRadii.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(PclRadii.md),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: PclSpacing.minTouchTarget),
          padding: const EdgeInsets.symmetric(
            horizontal: PclSpacing.md,
            vertical: PclSpacing.md,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PclRadii.md),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Icon(icon, size: 20, color: accentColor),
              const SizedBox(width: PclSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
