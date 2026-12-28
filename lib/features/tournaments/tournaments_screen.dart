import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pcl_api_client/pcl_api_client.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_domain/pcl_domain.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

class TournamentsScreen extends ConsumerStatefulWidget {
  const TournamentsScreen({super.key});

  @override
  ConsumerState<TournamentsScreen> createState() => _TournamentsScreenState();
}

class _TournamentsScreenState extends ConsumerState<TournamentsScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  TournamentStatus? _statusFilter;
  String? _busyTournamentId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<TournamentSummary> _filterItems(List<TournamentSummary> items) {
    final q = _searchQuery.trim().toLowerCase();
    return items.where((t) {
      if (_statusFilter != null && t.status != _statusFilter) return false;
      if (q.isEmpty) return true;
      return t.name.toLowerCase().contains(q) ||
          t.slug.toLowerCase().contains(q) ||
          (t.organizerName?.toLowerCase().contains(q) ?? false);
    }).toList(growable: false);
  }

  Future<void> _toggleVisibility(TournamentSummary t, PclStrings s) async {
    final nextPublic = !t.isPublic;
    final confirmed = await PclDialogs.confirm(
      context,
      title: nextPublic ? s.publish : s.makePrivate,
      message: nextPublic
          ? 'Make "${t.name}" publicly visible to spectators?'
          : 'Hide "${t.name}" from public spectator listings?',
      confirmLabel: nextPublic ? s.publish : s.makePrivate,
      cancelLabel: s.cancel,
      icon: nextPublic ? Icons.public_rounded : Icons.visibility_off_outlined,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyTournamentId = t.id);
    try {
      await ref.read(apiClientProvider).updateTournamentStatus(
            tournamentId: t.id,
            status: t.status,
            isPublic: nextPublic,
          );
      ref.invalidate(tournamentsProvider);
      ref.invalidate(platformMetricsProvider);
      ref.invalidate(auditProvider);
    } on PclApiException catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.connectionFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _busyTournamentId = null);
    }
  }

  Future<void> _archiveTournament(TournamentSummary t, PclStrings s) async {
    final confirmed = await PclDialogs.confirm(
      context,
      title: s.archive,
      message:
          'Archive "${t.name}" and mark it private? Existing match records remain preserved.',
      confirmLabel: s.archive,
      cancelLabel: s.cancel,
      destructive: true,
      icon: Icons.archive_outlined,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyTournamentId = t.id);
    try {
      await ref.read(apiClientProvider).updateTournamentStatus(
            tournamentId: t.id,
            status: TournamentStatus.archived,
            isPublic: false,
          );
      ref.invalidate(tournamentsProvider);
      ref.invalidate(platformMetricsProvider);
      ref.invalidate(auditProvider);
    } on PclApiException catch (err) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(err.message)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.connectionFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _busyTournamentId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = PclStrings.of(context);
    final tournamentsAsync = ref.watch(tournamentsProvider);
    final metrics = ref.watch(platformMetricsProvider).valueOrNull;

    final showFab = tournamentsAsync.maybeWhen(
      data: (items) => items.isNotEmpty && _filterItems(items).isNotEmpty,
      orElse: () => false,
    );

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(tournamentsProvider);
          ref.invalidate(platformMetricsProvider);
        },
        child: tournamentsAsync.when(
          loading: () => ListView.separated(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(PclSpacing.pageMargin),
            itemCount: 4,
            separatorBuilder: (_, __) => const SizedBox(height: PclSpacing.md),
            itemBuilder: (_, __) => const PclSkeletonCard(height: 120, structured: true),
          ),
          error: (e, _) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(PclSpacing.pageMargin),
            children: [
              PclErrorBanner(
                title: s.allTournaments,
                message: e.toString(),
                retryLabel: s.retry,
                onRetry: () => ref.invalidate(tournamentsProvider),
              ),
            ],
          ),
          data: (items) {
            final filtered = _filterItems(items);
            final theme = Theme.of(context);
            final scheme = theme.colorScheme;

            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    PclSpacing.pageMargin,
                    PclSpacing.pageMargin,
                    PclSpacing.pageMargin,
                    PclSpacing.sm,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.allTournaments,
                                    style: theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${items.length} ${s.platformTournaments}',
                                    style: PclTheme.tabular(
                                      theme.textTheme.labelSmall?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ) ??
                                          const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: PclSpacing.md),
                        TextField(
                          controller: _searchCtrl,
                          onChanged: (v) => setState(() => _searchQuery = v),
                          decoration: InputDecoration(
                            hintText: '${s.search}...',
                            prefixIcon: const Icon(Icons.search_rounded, size: 20),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded, size: 18),
                                    onPressed: () {
                                      _searchCtrl.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                  )
                                : null,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                        ),
                        const SizedBox(height: PclSpacing.sm),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _FilterChipPill(
                                label: '${s.all} (${items.length})',
                                selected: _statusFilter == null,
                                onTap: () => setState(() => _statusFilter = null),
                              ),
                              const SizedBox(width: 6),
                              _FilterChipPill(
                                label:
                                    '${s.statusOngoing} (${items.where((t) => t.status == TournamentStatus.ongoing).length})',
                                selected: _statusFilter == TournamentStatus.ongoing,
                                onTap: () => setState(
                                  () => _statusFilter = TournamentStatus.ongoing,
                                ),
                              ),
                              const SizedBox(width: 6),
                              _FilterChipPill(
                                label:
                                    '${s.statusUpcoming} (${items.where((t) => t.status == TournamentStatus.upcoming).length})',
                                selected: _statusFilter == TournamentStatus.upcoming,
                                onTap: () => setState(
                                  () => _statusFilter = TournamentStatus.upcoming,
                                ),
                              ),
                              const SizedBox(width: 6),
                              _FilterChipPill(
                                label:
                                    '${s.statusCompleted} (${items.where((t) => t.status == TournamentStatus.completed).length})',
                                selected: _statusFilter == TournamentStatus.completed,
                                onTap: () => setState(
                                  () => _statusFilter = TournamentStatus.completed,
                                ),
                              ),
                              const SizedBox(width: 6),
                              _FilterChipPill(
                                label:
                                    '${s.statusArchived} (${items.where((t) => t.status == TournamentStatus.archived).length})',
                                selected: _statusFilter == TournamentStatus.archived,
                                onTap: () => setState(
                                  () => _statusFilter = TournamentStatus.archived,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: PclEmptyState(
                      icon: Icons.emoji_events_outlined,
                      title: s.noTournaments,
                      message: s.noTournamentsHint,
                      actionLabel: s.createTournament,
                      onAction: () => context.push('/tournaments/new'),
                    ),
                  )
                else if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: PclEmptyState(
                      icon: Icons.filter_list_off_rounded,
                      title: s.noMatchingTournaments,
                      message: s.noTournamentsHint,
                      actionLabel: s.clearFilters,
                      onAction: () => setState(() {
                        _searchCtrl.clear();
                        _searchQuery = '';
                        _statusFilter = null;
                      }),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(
                      PclSpacing.pageMargin,
                      PclSpacing.xs,
                      PclSpacing.pageMargin,
                      88,
                    ),
                    sliver: SliverList.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const SizedBox(height: PclSpacing.md),
                      itemBuilder: (context, index) {
                        final t = filtered[index];
                        final teamCount =
                            metrics?.teamCountsByTournament[t.id] ?? t.teamCount;
                        final matchCount =
                            metrics?.matchCountsByTournament[t.id] ?? t.matchCount;
                        final busy = _busyTournamentId == t.id;

                        return _TournamentCard(
                          tournament: t,
                          teamCount: teamCount,
                          matchCount: matchCount,
                          busy: busy,
                          strings: s,
                          onEdit: () => context.push('/tournaments/${t.id}/edit'),
                          onToggleVisibility: () => _toggleVisibility(t, s),
                          onArchive: () => _archiveTournament(t, s),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
      floatingActionButton: showFab
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/tournaments/new'),
              icon: const Icon(Icons.add_rounded),
              label: Text(s.createTournament),
            )
          : null,
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected ? PclColors.primaryGreen : scheme.surface,
      borderRadius: BorderRadius.circular(PclRadii.full),
      child: InkWell(
        borderRadius: BorderRadius.circular(PclRadii.full),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PclRadii.full),
            border: selected ? null : Border.all(color: scheme.outlineVariant),
          ),
          child: Text(
            label,
            style: PclTheme.tabular(
              TextStyle(
                color: selected ? PclColors.darkBackground : scheme.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TournamentCard extends StatelessWidget {
  const _TournamentCard({
    required this.tournament,
    required this.teamCount,
    required this.matchCount,
    required this.busy,
    required this.strings,
    required this.onEdit,
    required this.onToggleVisibility,
    required this.onArchive,
  });

  final TournamentSummary tournament;
  final int teamCount;
  final int matchCount;
  final bool busy;
  final PclStrings strings;
  final VoidCallback onEdit;
  final VoidCallback onToggleVisibility;
  final VoidCallback onArchive;

  Widget _statusBadge(TournamentStatus status) => switch (status) {
        TournamentStatus.ongoing => PclStatusBadge.ongoing(strings.statusOngoing),
        TournamentStatus.upcoming => PclStatusBadge.warning(strings.statusUpcoming),
        TournamentStatus.completed => PclStatusBadge.neutral(strings.statusCompleted),
        TournamentStatus.archived => PclStatusBadge.neutral(strings.statusArchived),
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final orgLabel = (tournament.organizerName != null &&
            tournament.organizerName!.trim().isNotEmpty)
        ? tournament.organizerName!.trim()
        : tournament.slug;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PclSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                _statusBadge(tournament.status),
                const SizedBox(width: PclSpacing.sm),
                PclStatusBadge(
                  label: tournament.isPublic ? strings.public : strings.privateLabel,
                  color: tournament.isPublic
                      ? PclColors.primaryGreen
                      : PclColors.secondaryText,
                ),
                const Spacer(),
                if (busy)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: PclSpacing.sm),
            Text(
              tournament.name,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${strings.organizer}: $orgLabel · ${tournament.defaultOvers} ${strings.overs}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: PclSpacing.md),
            const Divider(height: 1),
            const SizedBox(height: PclSpacing.sm),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '$teamCount ${strings.teams} · $matchCount ${strings.matches}',
                    style: PclTheme.tabular(
                      theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ) ??
                          const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: busy ? null : onEdit,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  child: Text(strings.edit),
                ),
                const SizedBox(width: 4),
                OutlinedButton(
                  onPressed: busy ? null : onToggleVisibility,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  child: Text(
                    tournament.isPublic ? strings.makePrivate : strings.publish,
                  ),
                ),
                if (tournament.status != TournamentStatus.archived) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: strings.archive,
                    onPressed: busy ? null : onArchive,
                    icon: const Icon(Icons.archive_outlined, size: 18),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
