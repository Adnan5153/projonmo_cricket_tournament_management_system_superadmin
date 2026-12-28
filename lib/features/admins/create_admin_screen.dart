import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pcl_api_client/pcl_api_client.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

class CreateAdminScreen extends ConsumerStatefulWidget {
  const CreateAdminScreen({super.key});

  @override
  ConsumerState<CreateAdminScreen> createState() => _CreateAdminScreenState();
}

class _CreateAdminScreenState extends ConsumerState<CreateAdminScreen> {
  static final RegExp _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static const List<({String key, String label})> _quickPermissions = [
    (key: 'scoring.record', label: 'Live Scoring'),
    (key: 'commentary.manage', label: 'Commentary'),
    (key: 'fixtures.manage', label: 'Fixtures'),
    (key: 'broadcast.manage', label: 'Broadcasting'),
  ];

  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  bool _obscurePass = true;
  bool _obscureConfirm = true;
  bool _showFullMatrix = false;
  bool _submitting = false;
  String? _error;
  String? _createdAdminId;

  final Set<String> _selectedTournamentIds = {};
  final Set<String> _selectedPermissionKeys = {
    'scoring.record',
    'commentary.manage',
    'fixtures.manage',
  };
  final Set<String> _syncedTournamentIds = {};

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'TA';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String? _validate(PclStrings s) {
    if (_createdAdminId != null) return null;
    if (_nameCtrl.text.trim().length < 2) {
      return '${s.fullName}: min 2 characters required.';
    }
    if (!_emailRegex.hasMatch(_emailCtrl.text.trim())) {
      return '${s.email}: enter a valid email address.';
    }
    if (_passCtrl.text.length < 10) {
      return s.passwordMinLength;
    }
    if (_passCtrl.text != _confirmPassCtrl.text) {
      return s.passwordsDoNotMatch;
    }
    return null;
  }

  Future<void> _submit(PclStrings s) async {
    final validationErr = _validate(s);
    if (validationErr != null) {
      setState(() => _error = validationErr);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final client = ref.read(apiClientProvider);
    try {
      if (_createdAdminId == null) {
        final created = await client.createAdmin(
          email: _emailCtrl.text.trim().toLowerCase(),
          fullName: _nameCtrl.text.trim(),
          password: _passCtrl.text,
        );
        _createdAdminId = created.id;
        ref.invalidate(adminsProvider);
      }

      final adminId = _createdAdminId!;
      final availableKeys = ref
          .read(permissionsProvider)
          .valueOrNull
          ?.map((p) => p.key)
          .toSet();
      final keysToAssign = availableKeys != null && availableKeys.isNotEmpty
          ? _selectedPermissionKeys.where(availableKeys.contains).toList()
          : _selectedPermissionKeys.toList();

      for (final tournamentId in _selectedTournamentIds) {
        if (_syncedTournamentIds.contains(tournamentId)) continue;
        await client.assignTournamentPermissions(
          tournamentId: tournamentId,
          userId: adminId,
          isActive: true,
          permissionKeys: keysToAssign,
        );
        _syncedTournamentIds.add(tournamentId);
      }

      ref.invalidate(adminsProvider);
      ref.invalidate(auditProvider);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.saved)),
        );
        context.pop(true);
      }
    } on PclApiException catch (err) {
      if (mounted) setState(() => _error = err.message);
    } catch (_) {
      if (mounted) setState(() => _error = s.connectionFailed);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = PclStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tournamentsAsync = ref.watch(tournamentsProvider);
    final permissionsAsync = ref.watch(permissionsProvider);
    final accountLocked = _createdAdminId != null;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          s.createAdministrator,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(PclSpacing.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(PclSpacing.lg),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: PclColors.deepNavy,
                      child: Text(
                        _initials(_nameCtrl.text),
                        style: const TextStyle(
                          color: PclColors.primaryGreen,
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: PclSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _nameCtrl.text.trim().isEmpty
                                ? s.tournamentAdminRole
                                : _nameCtrl.text.trim(),
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            s.tournamentAdminRole,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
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
              child: Padding(
                padding: const EdgeInsets.all(PclSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _nameCtrl,
                      enabled: !accountLocked && !_submitting,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: s.fullName,
                        hintText: 'e.g. Tariqul Hasan',
                      ),
                    ),
                    const SizedBox(height: PclSpacing.md),
                    TextField(
                      controller: _emailCtrl,
                      enabled: !accountLocked && !_submitting,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        labelText: s.email,
                        hintText: 'tariq@pclcricket.org',
                      ),
                    ),
                    const SizedBox(height: PclSpacing.md),
                    TextField(
                      controller: _passCtrl,
                      enabled: !accountLocked && !_submitting,
                      obscureText: _obscurePass,
                      decoration: InputDecoration(
                        labelText: '${s.password} (min 10)',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePass
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _obscurePass = !_obscurePass),
                        ),
                      ),
                    ),
                    const SizedBox(height: PclSpacing.md),
                    TextField(
                      controller: _confirmPassCtrl,
                      enabled: !accountLocked && !_submitting,
                      obscureText: _obscureConfirm,
                      decoration: InputDecoration(
                        labelText: s.confirmPassword,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureConfirm
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: () => setState(
                            () => _obscureConfirm = !_obscureConfirm,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: PclSpacing.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(PclSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.assignTournaments,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: PclSpacing.sm),
                    tournamentsAsync.when(
                      loading: () =>
                          const PclSkeletonCard(height: 64, structured: false),
                      error: (e, _) => PclErrorBanner(
                        message: e.toString(),
                        retryLabel: s.retry,
                        onRetry: () => ref.invalidate(tournamentsProvider),
                      ),
                      data: (tournaments) {
                        if (tournaments.isEmpty) {
                          return Text(
                            s.noTournaments,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          );
                        }
                        return Column(
                          children: tournaments.map((t) {
                            final checked =
                                _selectedTournamentIds.contains(t.id);
                            return CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              value: checked,
                              activeColor: PclColors.primaryGreen,
                              title: Text(t.name),
                              subtitle: Text('${t.defaultOvers} ${s.overs}'),
                              onChanged: _submitting
                                  ? null
                                  : (val) {
                                      setState(() {
                                        if (val == true) {
                                          _selectedTournamentIds.add(t.id);
                                        } else {
                                          _selectedTournamentIds.remove(t.id);
                                        }
                                      });
                                    },
                            );
                          }).toList(),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: PclSpacing.md),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(PclSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          s.initialPermissions,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        TextButton(
                          onPressed: () => setState(
                            () => _showFullMatrix = !_showFullMatrix,
                          ),
                          child: Text(s.fullMatrix),
                        ),
                      ],
                    ),
                    const SizedBox(height: PclSpacing.xs),
                    if (!_showFullMatrix)
                      Wrap(
                        spacing: PclSpacing.sm,
                        runSpacing: 4,
                        children: _quickPermissions.map((item) {
                          final checked =
                              _selectedPermissionKeys.contains(item.key);
                          return SizedBox(
                            width: 156,
                            child: CheckboxListTile(
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              dense: true,
                              activeColor: PclColors.primaryGreen,
                              value: checked,
                              title: Text(
                                item.label,
                                style: theme.textTheme.labelMedium,
                              ),
                              onChanged: _submitting
                                  ? null
                                  : (val) {
                                      setState(() {
                                        if (val == true) {
                                          _selectedPermissionKeys.add(item.key);
                                        } else {
                                          _selectedPermissionKeys
                                              .remove(item.key);
                                        }
                                      });
                                    },
                            ),
                          );
                        }).toList(),
                      )
                    else
                      permissionsAsync.when(
                        loading: () =>
                            const PclSkeletonCard(height: 80, structured: false),
                        error: (e, _) => PclErrorBanner(
                          message: e.toString(),
                          retryLabel: s.retry,
                          onRetry: () => ref.invalidate(permissionsProvider),
                        ),
                        data: (perms) {
                          if (perms.isEmpty) {
                            return Text(
                              'Permissions catalog is empty.',
                              style: theme.textTheme.bodySmall,
                            );
                          }
                          return Column(
                            children: perms.map((p) {
                              final checked =
                                  _selectedPermissionKeys.contains(p.key);
                              return CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                activeColor: PclColors.primaryGreen,
                                value: checked,
                                title: Text(
                                  p.key,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  p.description,
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onChanged: _submitting
                                    ? null
                                    : (val) {
                                        setState(() {
                                          if (val == true) {
                                            _selectedPermissionKeys.add(p.key);
                                          } else {
                                            _selectedPermissionKeys
                                                .remove(p.key);
                                          }
                                        });
                                      },
                              );
                            }).toList(),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: PclSpacing.lg),
            FilledButton(
              onPressed: _submitting ? null : () => _submit(s),
              child: _submitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: PclColors.darkBackground,
                      ),
                    )
                  : Text(s.createAdministrator),
            ),
            const SizedBox(height: PclSpacing.lg),
          ],
        ),
      ),
    );
  }
}
