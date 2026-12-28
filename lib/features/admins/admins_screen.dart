import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pcl_api_client/pcl_api_client.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_domain/pcl_domain.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

class AdminsScreen extends ConsumerStatefulWidget {
  const AdminsScreen({super.key});

  @override
  ConsumerState<AdminsScreen> createState() => _AdminsScreenState();
}

class _AdminsScreenState extends ConsumerState<AdminsScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  UserStatus? _statusFilter;
  String? _busyUserId;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<AdminSummary> _filterAdmins(
    List<AdminSummary> admins,
    Map<String, String> tournamentNames,
  ) {
    final q = _searchQuery.trim().toLowerCase();
    return admins.where((a) {
      if (_statusFilter != null && a.status != _statusFilter) return false;
      if (q.isEmpty) return true;
      final matchesIdentity = a.fullName.toLowerCase().contains(q) ||
          a.email.toLowerCase().contains(q);
      if (matchesIdentity) return true;
      return a.assignments.any((asgn) {
        final tName = tournamentNames[asgn.tournamentId] ?? '';
        return tName.toLowerCase().contains(q);
      });
    }).toList(growable: false);
  }

  Future<void> _toggleStatus(AdminSummary admin, PclStrings s) async {
    if (admin.role != UserRole.tournamentAdmin) return;
    final nextStatus = admin.status == UserStatus.active
        ? UserStatus.suspended
        : UserStatus.active;
    final suspending = nextStatus == UserStatus.suspended;

    final confirmed = await PclDialogs.confirm(
      context,
      title: suspending ? s.suspend : s.reactivate,
      message: suspending
          ? 'Suspend "${admin.fullName}"? Active sessions will be revoked immediately.'
          : 'Reactivate "${admin.fullName}" so they can sign in again?',
      confirmLabel: suspending ? s.suspend : s.reactivate,
      cancelLabel: s.cancel,
      destructive: suspending,
      icon: suspending
          ? Icons.person_off_outlined
          : Icons.verified_user_outlined,
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyUserId = admin.id);
    try {
      await ref.read(apiClientProvider).updateAdminStatus(
            userId: admin.id,
            status: nextStatus,
          );
      ref.invalidate(adminsProvider);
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
      if (mounted) setState(() => _busyUserId = null);
    }
  }

  void _openDetailsSheet(
    BuildContext context,
    AdminSummary admin,
    Map<String, String> tournamentNames,
    PclStrings s,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        final scheme = theme.colorScheme;
        return SingleChildScrollView(
          padding: const EdgeInsets.all(PclSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: PclColors.deepNavy,
                    child: Text(
                      _initials(admin.fullName),
                      style: const TextStyle(
                        color: PclColors.primaryGreen,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: PclSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          admin.fullName,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          admin.email,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _statusBadge(admin.status, s),
                ],
              ),
              const SizedBox(height: PclSpacing.md),
              Wrap(
                spacing: PclSpacing.sm,
                children: [
                  PclStatusBadge(
                    label: admin.role == UserRole.superAdmin
                        ? s.superAdminRole
                        : s.tournamentAdminRole,
                    color: admin.role == UserRole.superAdmin
                        ? PclColors.primaryGreen
                        : PclColors.secondaryText,
                  ),
                ],
              ),
              const SizedBox(height: PclSpacing.md),
              const Divider(height: 1),
              const SizedBox(height: PclSpacing.md),
              Text(
                s.assignTournaments,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: PclSpacing.sm),
              if (admin.assignments.isEmpty)
                Text(
                  s.noAdminsAssigned,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: admin.assignments.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: PclSpacing.sm),
                    itemBuilder: (_, idx) {
                      final asgn = admin.assignments[idx];
                      final tName =
                          tournamentNames[asgn.tournamentId] ?? asgn.tournamentId;
                      return Container(
                        padding: const EdgeInsets.all(PclSpacing.md),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(PclRadii.md),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tName,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                PclStatusBadge(
                                  label: asgn.isActive
                                      ? s.active
                                      : s.deactivated,
                                  color: asgn.isActive
                                      ? PclColors.primaryGreen
                                      : PclColors.secondaryText,
                                ),
                              ],
                            ),
                            if (asgn.permissionKeys.isNotEmpty) ...[
                              const SizedBox(height: PclSpacing.xs),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: asgn.permissionKeys
                                    .map(
                                      (k) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: scheme.primaryContainer,
                                          borderRadius:
                                              BorderRadius.circular(PclRadii.full),
                                        ),
                                        child: Text(
                                          k,
                                          style: TextStyle(
                                            color: scheme.onPrimaryContainer,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),
                            ],
                          ],
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: PclSpacing.md),
              if (admin.role == UserRole.tournamentAdmin)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    icon: const Icon(Icons.security_rounded, size: 18),
                    label: Text(s.assignPermissions),
                    onPressed: () {
                      Navigator.pop(ctx);
                      context.push('/permissions?adminId=${admin.id}');
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    final list = parts.toList();
    if (list.isEmpty) return '?';
    if (list.length == 1) return list.first[0].toUpperCase();
    return '${list.first[0]}${list.last[0]}'.toUpperCase();
  }

  Widget _statusBadge(UserStatus status, PclStrings s) => switch (status) {
        UserStatus.active => PclStatusBadge.ongoing(s.active),
        UserStatus.suspended => PclStatusBadge.warning(s.suspended),
        UserStatus.deactivated => PclStatusBadge.neutral(s.deactivated),
      };

  @override
  Widget build(BuildContext context) {
    final s = PclStrings.of(context);
    final adminsAsync = ref.watch(adminsProvider);
    final tournaments =
        ref.watch(tournamentsProvider).valueOrNull ?? const <TournamentSummary>[];
    final totalPerms =
        (ref.watch(permissionsProvider).valueOrNull?.length ?? 14).clamp(1, 99);
    final tournamentNames = {for (final t in tournaments) t.id: t.name};

    final showFab = adminsAsync.maybeWhen(
      data: (admins) =>
          admins.isNotEmpty && _filterAdmins(admins, tournamentNames).isNotEmpty,
      orElse: () => false,
    );

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(adminsProvider),
        child: adminsAsync.when(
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
                title: s.administrators,
                message: e.toString(),
                retryLabel: s.retry,
                onRetry: () => ref.invalidate(adminsProvider),
              ),
            ],
          ),
          data: (admins) {
            final filtered = _filterAdmins(admins, tournamentNames);
            final theme = Theme.of(context);
            final scheme = theme.colorScheme;
            final tournamentAdminCount = admins
                .where((a) => a.role == UserRole.tournamentAdmin)
                .length;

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
                        Text(
                          s.administrators,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '$tournamentAdminCount ${s.tournamentAdmins}',
                          style: PclTheme.tabular(
                            theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ) ??
                                const TextStyle(fontSize: 12),
                          ),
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
                              _AdminFilterPill(
                                label: '${s.all} (${admins.length})',
                                selected: _statusFilter == null,
                                onTap: () => setState(() => _statusFilter = null),
                              ),
                              const SizedBox(width: 6),
                              _AdminFilterPill(
                                label:
                                    '${s.active} (${admins.where((a) => a.status == UserStatus.active).length})',
                                selected: _statusFilter == UserStatus.active,
                                onTap: () => setState(
                                  () => _statusFilter = UserStatus.active,
                                ),
                              ),
                              const SizedBox(width: 6),
                              _AdminFilterPill(
                                label:
                                    '${s.suspended} (${admins.where((a) => a.status == UserStatus.suspended).length})',
                                selected: _statusFilter == UserStatus.suspended,
                                onTap: () => setState(
                                  () => _statusFilter = UserStatus.suspended,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (admins.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: PclEmptyState(
                      icon: Icons.admin_panel_settings_outlined,
                      title: s.noAdmins,
                      message: s.noTournamentAdminsFound,
                      actionLabel: s.addAdmin,
                      onAction: () => context.push('/admins/new'),
                    ),
                  )
                else if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: PclEmptyState(
                      icon: Icons.filter_list_off_rounded,
                      title: s.noAdmins,
                      message: s.search,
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
                      itemBuilder: (context, idx) {
                        final a = filtered[idx];
                        final activeAssignments = a.assignments
                            .where((asgn) => asgn.isActive)
                            .toList(growable: false);
                        final uniquePerms = activeAssignments
                            .expand((asgn) => asgn.permissionKeys)
                            .toSet()
                            .length;
                        final assignedSummary = activeAssignments.isEmpty
                            ? s.noAdminsAssigned
                            : activeAssignments
                                .map((asgn) =>
                                    tournamentNames[asgn.tournamentId] ??
                                    asgn.tournamentId)
                                .join(', ');
                        final busy = _busyUserId == a.id;

                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(PclSpacing.lg),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    CircleAvatar(
                                      radius: 22,
                                      backgroundColor: PclColors.deepNavy,
                                      child: Text(
                                        _initials(a.fullName),
                                        style: const TextStyle(
                                          color: PclColors.primaryGreen,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: PclSpacing.md),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  a.fullName,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: theme.textTheme.titleMedium
                                                      ?.copyWith(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: PclSpacing.sm),
                                              _statusBadge(a.status, s),
                                            ],
                                          ),
                                          Text(
                                            a.email,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodySmall?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            a.role == UserRole.superAdmin
                                                ? s.superAdminRole
                                                : '$assignedSummary · $uniquePerms/$totalPerms Perms',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: PclTheme.tabular(
                                              theme.textTheme.labelSmall?.copyWith(
                                                    color: a.role ==
                                                            UserRole.superAdmin
                                                        ? scheme.onSurfaceVariant
                                                        : (theme.brightness ==
                                                                Brightness.dark
                                                            ? PclColors.primaryGreen
                                                            : PclColors.primary40),
                                                    fontWeight: FontWeight.w700,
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
                                const Divider(height: 1),
                                const SizedBox(height: PclSpacing.sm),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        style: OutlinedButton.styleFrom(
                                          minimumSize: const Size(0, 38),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                        ),
                                        onPressed: busy
                                            ? null
                                            : () => _openDetailsSheet(
                                                  context,
                                                  a,
                                                  tournamentNames,
                                                  s,
                                                ),
                                        child: Text(s.details),
                                      ),
                                    ),
                                    if (a.role == UserRole.tournamentAdmin) ...[
                                      const SizedBox(width: PclSpacing.sm),
                                      Expanded(
                                        child: OutlinedButton(
                                          style: OutlinedButton.styleFrom(
                                            minimumSize: const Size(0, 38),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                          ),
                                          onPressed: busy
                                              ? null
                                              : () => context.push(
                                                    '/permissions?adminId=${a.id}',
                                                  ),
                                          child: Text(s.assign),
                                        ),
                                      ),
                                      const SizedBox(width: PclSpacing.sm),
                                      Expanded(
                                        child: FilledButton(
                                          style: FilledButton.styleFrom(
                                            minimumSize: const Size(0, 38),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                            ),
                                            backgroundColor:
                                                a.status == UserStatus.active
                                                    ? scheme.errorContainer
                                                    : PclColors.primaryGreen,
                                            foregroundColor:
                                                a.status == UserStatus.active
                                                    ? scheme.onErrorContainer
                                                    : PclColors.darkBackground,
                                          ),
                                          onPressed: busy
                                              ? null
                                              : () => _toggleStatus(a, s),
                                          child: Text(
                                            a.status == UserStatus.active
                                                ? s.suspend
                                                : s.reactivate,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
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
              onPressed: () => context.push('/admins/new'),
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: Text(s.addAdmin),
            )
          : null,
    );
  }
}

class _AdminFilterPill extends StatelessWidget {
  const _AdminFilterPill({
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
