import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pcl_api_client/pcl_api_client.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_domain/pcl_domain.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

class PermissionManagementScreen extends ConsumerStatefulWidget {
  const PermissionManagementScreen({
    super.key,
    this.initialAdminId,
    this.initialTournamentId,
  });

  final String? initialAdminId;
  final String? initialTournamentId;

  @override
  ConsumerState<PermissionManagementScreen> createState() =>
      _PermissionManagementScreenState();
}

class _PermissionManagementScreenState
    extends ConsumerState<PermissionManagementScreen> {
  static const Map<String, String> _friendlyTitles = {
    'tournament.edit': 'Tournament Management',
    'teams.manage': 'Team Management',
    'players.manage': 'Player Management',
    'groups.manage': 'Groups & Stages',
    'qualifications.manage': 'Qualification Management',
    'fixtures.manage': 'Fixture Management',
    'match.setup': 'Match Setup & Toss',
    'scoring.record': 'Live Scoring',
    'delivery.correct': 'Score Correction',
    'score.manual_adjust': 'Manual Score Adjustment',
    'commentary.manage': 'Commentary',
    'broadcast.manage': 'Live Broadcasting',
    'match.finalize': 'Match Finalization',
    'announcements.manage': 'Announcements',
  };

  final _reasonCtrl = TextEditingController();
  String? _selectedAdminId;
  String? _selectedTournamentId;
  bool _isActive = true;
  final Set<String> _selectedKeys = {};
  bool _initializedSelection = false;
  bool _saving = false;
  String? _error;
  bool _savedNotice = false;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  String _titleForKey(String key) {
    final mapped = _friendlyTitles[key];
    if (mapped != null) return mapped;
    return key
        .split('.')
        .map((p) => p.isEmpty ? p : '${p[0].toUpperCase()}${p.substring(1)}')
        .join(' ');
  }

  void _syncFromAssignment(
    List<AdminSummary> tAdmins,
    List<TournamentSummary> tournaments,
  ) {
    if (tAdmins.isEmpty || tournaments.isEmpty) return;

    if (!_initializedSelection) {
      _initializedSelection = true;
      _selectedAdminId = tAdmins.any((a) => a.id == widget.initialAdminId)
          ? widget.initialAdminId
          : tAdmins.first.id;
      _selectedTournamentId =
          tournaments.any((t) => t.id == widget.initialTournamentId)
              ? widget.initialTournamentId
              : tournaments.first.id;
      _loadAssignmentState(tAdmins);
    } else {
      if (_selectedAdminId != null &&
          !tAdmins.any((a) => a.id == _selectedAdminId)) {
        _selectedAdminId = tAdmins.first.id;
        _loadAssignmentState(tAdmins);
      }
      if (_selectedTournamentId != null &&
          !tournaments.any((t) => t.id == _selectedTournamentId)) {
        _selectedTournamentId = tournaments.first.id;
        _loadAssignmentState(tAdmins);
      }
    }
  }

  void _loadAssignmentState(List<AdminSummary> tAdmins) {
    final admin = tAdmins.where((a) => a.id == _selectedAdminId).firstOrNull;
    final tid = _selectedTournamentId;
    if (admin == null || tid == null) return;

    final existing = admin.assignments
        .where((asgn) => asgn.tournamentId == tid)
        .firstOrNull;
    _selectedKeys.clear();
    if (existing != null) {
      _isActive = existing.isActive;
      _selectedKeys.addAll(existing.permissionKeys);
    } else {
      _isActive = true;
    }
  }

  Future<void> _save(PclStrings s) async {
    final adminId = _selectedAdminId;
    final tournamentId = _selectedTournamentId;
    if (adminId == null || tournamentId == null) return;

    setState(() {
      _saving = true;
      _error = null;
      _savedNotice = false;
    });

    try {
      final reason = _reasonCtrl.text.trim();
      await ref.read(apiClientProvider).assignTournamentPermissions(
            tournamentId: tournamentId,
            userId: adminId,
            isActive: _isActive,
            permissionKeys: _selectedKeys.toList(),
            reason: reason.isEmpty ? null : reason,
          );
      ref.invalidate(adminsProvider);
      ref.invalidate(auditProvider);
      if (mounted) {
        setState(() => _savedNotice = true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.permissionsSaved)),
        );
      }
    } on PclApiException catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = s.connectionFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = PclStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final adminsAsync = ref.watch(adminsProvider);
    final tournamentsAsync = ref.watch(tournamentsProvider);
    final permissionsAsync = ref.watch(permissionsProvider);

    final isLoading = adminsAsync.isLoading ||
        tournamentsAsync.isLoading ||
        permissionsAsync.isLoading;
    final firstError = adminsAsync.error ??
        tournamentsAsync.error ??
        permissionsAsync.error;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          s.assignPermissions,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: isLoading
          ? ListView.separated(
              padding: const EdgeInsets.all(PclSpacing.pageMargin),
              itemCount: 4,
              separatorBuilder: (_, __) => const SizedBox(height: PclSpacing.md),
              itemBuilder: (_, __) =>
                  const PclSkeletonCard(height: 96, structured: true),
            )
          : firstError != null
              ? Padding(
                  padding: const EdgeInsets.all(PclSpacing.pageMargin),
                  child: PclErrorBanner(
                    title: s.assignPermissions,
                    message: firstError.toString(),
                    retryLabel: s.retry,
                    onRetry: () {
                      ref.invalidate(adminsProvider);
                      ref.invalidate(tournamentsProvider);
                      ref.invalidate(permissionsProvider);
                    },
                  ),
                )
              : Builder(
                  builder: (context) {
                    final allAdmins =
                        adminsAsync.valueOrNull ?? const <AdminSummary>[];
                    final tAdmins = allAdmins
                        .where((a) => a.role == UserRole.tournamentAdmin)
                        .toList(growable: false);
                    final tournaments = tournamentsAsync.valueOrNull ??
                        const <TournamentSummary>[];
                    final permissions = permissionsAsync.valueOrNull ??
                        const <PermissionItem>[];

                    if (tAdmins.isEmpty) {
                      return PclEmptyState(
                        icon: Icons.admin_panel_settings_outlined,
                        title: s.noAdmins,
                        message: s.noTournamentAdminsFound,
                        actionLabel: s.addAdmin,
                        onAction: () => context.push('/admins/new'),
                      );
                    }
                    if (tournaments.isEmpty) {
                      return PclEmptyState(
                        icon: Icons.emoji_events_outlined,
                        title: s.noTournaments,
                        message: s.noTournamentsHint,
                        actionLabel: s.createTournament,
                        onAction: () => context.push('/tournaments/new'),
                      );
                    }

                    _syncFromAssignment(tAdmins, tournaments);

                    return SingleChildScrollView(
                      padding: const EdgeInsets.all(PclSpacing.pageMargin),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(PclSpacing.lg),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  DropdownButtonFormField<String>(
                                    initialValue: _selectedAdminId,
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                      labelText: s.administrator,
                                    ),
                                    items: tAdmins
                                        .map(
                                          (a) => DropdownMenuItem(
                                            value: a.id,
                                            child: Text(
                                              '${a.fullName} (${a.email})',
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: _saving
                                        ? null
                                        : (val) {
                                            if (val == null) return;
                                            setState(() {
                                              _selectedAdminId = val;
                                              _savedNotice = false;
                                              _loadAssignmentState(tAdmins);
                                            });
                                          },
                                  ),
                                  const SizedBox(height: PclSpacing.md),
                                  DropdownButtonFormField<String>(
                                    initialValue: _selectedTournamentId,
                                    isExpanded: true,
                                    decoration: InputDecoration(
                                      labelText: s.tournament,
                                    ),
                                    items: tournaments
                                        .map(
                                          (t) => DropdownMenuItem(
                                            value: t.id,
                                            child: Text(
                                              t.name,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: _saving
                                        ? null
                                        : (val) {
                                            if (val == null) return;
                                            setState(() {
                                              _selectedTournamentId = val;
                                              _savedNotice = false;
                                              _loadAssignmentState(tAdmins);
                                            });
                                          },
                                  ),
                                  const SizedBox(height: PclSpacing.sm),
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(s.assignmentActive),
                                    value: _isActive,
                                    onChanged: _saving
                                        ? null
                                        : (v) => setState(() {
                                              _isActive = v;
                                              _savedNotice = false;
                                            }),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: PclSpacing.md),
                            PclErrorBanner(message: _error!),
                          ],
                          const SizedBox(height: PclSpacing.md),
                          Card(
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: [
                                for (int i = 0; i < permissions.length; i++) ...[
                                  if (i > 0) const Divider(height: 1),
                                  CheckboxListTile(
                                    activeColor: PclColors.primaryGreen,
                                    value: _selectedKeys
                                        .contains(permissions[i].key),
                                    title: Text(
                                      _titleForKey(permissions[i].key),
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          permissions[i].description,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          permissions[i].key,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color:
                                                theme.brightness == Brightness.dark
                                                    ? PclColors.primaryGreen
                                                    : PclColors.primary40,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    onChanged: _saving
                                        ? null
                                        : (checked) {
                                            setState(() {
                                              _savedNotice = false;
                                              if (checked == true) {
                                                _selectedKeys
                                                    .add(permissions[i].key);
                                              } else {
                                                _selectedKeys
                                                    .remove(permissions[i].key);
                                              }
                                            });
                                          },
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: PclSpacing.md),
                          TextField(
                            controller: _reasonCtrl,
                            enabled: !_saving,
                            decoration: InputDecoration(
                              labelText: s.auditReason,
                              hintText: s.auditReasonOptional,
                            ),
                          ),
                          const SizedBox(height: PclSpacing.lg),
                          FilledButton(
                            onPressed: _saving ? null : () => _save(s),
                            child: _saving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: PclColors.darkBackground,
                                    ),
                                  )
                                : Text(s.savePermissions),
                          ),
                          if (_savedNotice) ...[
                            const SizedBox(height: PclSpacing.md),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: PclSpacing.md,
                                vertical: PclSpacing.sm,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(PclRadii.md),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.check_circle_outline_rounded,
                                    color: scheme.onPrimaryContainer,
                                    size: 18,
                                  ),
                                  const SizedBox(width: PclSpacing.sm),
                                  Expanded(
                                    child: Text(
                                      s.permissionsSaved,
                                      style: TextStyle(
                                        color: scheme.onPrimaryContainer,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: PclSpacing.lg),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
