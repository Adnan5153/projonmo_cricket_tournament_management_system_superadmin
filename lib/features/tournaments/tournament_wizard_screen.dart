import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pcl_api_client/pcl_api_client.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_domain/pcl_domain.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

class TournamentWizardScreen extends ConsumerStatefulWidget {
  const TournamentWizardScreen({super.key, this.tournamentId});

  final String? tournamentId;

  @override
  ConsumerState<TournamentWizardScreen> createState() =>
      _TournamentWizardScreenState();
}

class _TournamentWizardScreenState
    extends ConsumerState<TournamentWizardScreen> {
  static final RegExp _slugRegex = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
  static const List<String> _fallbackDefaultAdminPerms = [
    'tournament.edit',
    'teams.manage',
    'players.manage',
    'fixtures.manage',
    'match.setup',
    'scoring.record',
    'commentary.manage',
  ];

  int _step = 0;
  bool _submitting = false;
  String? _error;
  String? _createdTournamentId;
  bool _hydratedDetail = false;
  bool _hydratedAdmins = false;

  final _nameCtrl = TextEditingController();
  final _slugCtrl = TextEditingController();
  final _organizerCtrl = TextEditingController();
  final _venuesCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _logoUrlCtrl = TextEditingController();
  final _coverUrlCtrl = TextEditingController();
  final _oversCtrl = TextEditingController(text: '20');
  final _powerplayCtrl = TextEditingController(text: '6');
  final _maxBowlerOversCtrl = TextEditingController(text: '4');

  bool _slugManuallyEdited = false;
  DateTime? _startDate;
  DateTime? _endDate;
  String _format = 'GROUP_KNOCKOUT_FINAL';
  String _competitionStructure = 'GROUP_KNOCKOUT';
  int _inningsCount = 2;
  bool _superOverOnTie = true;
  TournamentStatus _status = TournamentStatus.upcoming;
  bool _isPublic = false;

  TournamentStatus _initialStatus = TournamentStatus.upcoming;
  bool _initialIsPublic = false;
  final Map<String, bool> _initialAdminActiveById = {};
  final Map<String, List<String>> _initialAdminKeysById = {};
  final Set<String> _selectedAdminIds = {};

  bool get isEditMode => widget.tournamentId != null;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _slugCtrl.dispose();
    _organizerCtrl.dispose();
    _venuesCtrl.dispose();
    _descCtrl.dispose();
    _logoUrlCtrl.dispose();
    _coverUrlCtrl.dispose();
    _oversCtrl.dispose();
    _powerplayCtrl.dispose();
    _maxBowlerOversCtrl.dispose();
    super.dispose();
  }

  String _slugify(String raw) {
    final cleaned = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return cleaned;
  }

  void _hydrateFromDetail(Map<String, dynamic> data) {
    if (_hydratedDetail) return;
    _hydratedDetail = true;

    _nameCtrl.text = (data['name'] as String?) ?? '';
    _slugCtrl.text = (data['slug'] as String?) ?? '';
    _slugManuallyEdited = true;
    _organizerCtrl.text = (data['organizerName'] as String?) ?? '';
    _descCtrl.text = (data['description'] as String?) ?? '';
    _logoUrlCtrl.text = (data['logoUrl'] as String?) ?? '';
    _coverUrlCtrl.text = (data['coverImageUrl'] as String?) ?? '';

    final rawStart = data['startDate'];
    final rawEnd = data['endDate'];
    final parsedStart = rawStart is String ? DateTime.tryParse(rawStart) : null;
    final parsedEnd = rawEnd is String ? DateTime.tryParse(rawEnd) : null;
    _startDate = _normalizeDateOnly(parsedStart);
    _endDate = _normalizeDateOnly(parsedEnd);

    final rawVenues = data['venuesJson'] ?? data['venues'];
    if (rawVenues is List) {
      _venuesCtrl.text = rawVenues
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .join(', ');
    }

    _format = (data['format'] as String?) ?? 'GROUP_KNOCKOUT_FINAL';
    _inningsCount = (data['defaultInningsCount'] as num?)?.toInt() ?? 2;
    final overs = (data['defaultOvers'] as num?)?.toInt() ?? 20;
    _oversCtrl.text = '$overs';

    final rules = data['rulesJson'];
    if (rules is Map) {
      if (rules['powerplayOvers'] != null) {
        _powerplayCtrl.text = '${rules['powerplayOvers']}';
      }
      if (rules['maxOversPerBowler'] != null) {
        _maxBowlerOversCtrl.text = '${rules['maxOversPerBowler']}';
      }
      if (rules['superOverOnTie'] is bool) {
        _superOverOnTie = rules['superOverOnTie'] as bool;
      }
      if (rules['competitionStructure'] is String) {
        _competitionStructure = rules['competitionStructure'] as String;
      }
    }

    final rawStatus = data['status'] as String?;
    if (rawStatus != null) {
      _status = TournamentStatus.fromWire(rawStatus);
      _initialStatus = _status;
    }
    _isPublic = (data['isPublic'] as bool?) ?? false;
    _initialIsPublic = _isPublic;
  }

  void _hydrateAdmins(List<AdminSummary> admins) {
    if (_hydratedAdmins || !isEditMode) return;
    _hydratedAdmins = true;
    final tid = widget.tournamentId!;
    for (final admin in admins) {
      if (admin.role != UserRole.tournamentAdmin) continue;
      for (final a in admin.assignments) {
        if (a.tournamentId == tid) {
          _initialAdminActiveById[admin.id] = a.isActive;
          _initialAdminKeysById[admin.id] = List<String>.from(a.permissionKeys);
          if (a.isActive) {
            _selectedAdminIds.add(admin.id);
          }
          break;
        }
      }
    }
  }

  DateTime? _normalizeDateOnly(DateTime? d) =>
      d == null ? null : DateTime.utc(d.year, d.month, d.day);

  bool _isValidHttpUrl(String value) {
    final uri = Uri.tryParse(value);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  String? _validateStep(int stepIndex, PclStrings s) {
    switch (stepIndex) {
      case 0:
        if (_nameCtrl.text.trim().length < 3) {
          return '${s.tournamentName}: min 3 characters required.';
        }
        if (!isEditMode && !_slugRegex.hasMatch(_slugCtrl.text.trim())) {
          return '${s.slug}: use lowercase letters, numbers, and hyphens (e.g. pcl-2026).';
        }
        if (_startDate != null &&
            _endDate != null &&
            _normalizeDateOnly(_endDate)!
                .isBefore(_normalizeDateOnly(_startDate)!)) {
          return '${s.endDate} must be on or after ${s.startDate}.';
        }
        return null;
      case 1:
        final logo = _logoUrlCtrl.text.trim();
        if (logo.isNotEmpty && !_isValidHttpUrl(logo)) {
          return '${s.logoUrl}: ${s.invalidUrl}';
        }
        final cover = _coverUrlCtrl.text.trim();
        if (cover.isNotEmpty && !_isValidHttpUrl(cover)) {
          return '${s.coverImageUrl}: ${s.invalidUrl}';
        }
        return null;
      case 3:
        final overs = int.tryParse(_oversCtrl.text.trim());
        if (overs == null || overs < 1 || overs > 100) {
          return '${s.defaultOvers}: enter a value between 1 and 100.';
        }
        final ppText = _powerplayCtrl.text.trim();
        if (ppText.isNotEmpty) {
          final pp = int.tryParse(ppText);
          if (pp == null || pp < 0 || pp > overs) {
            return '${s.powerplayOvers}: enter a value between 0 and $overs.';
          }
        }
        final maxBowlerText = _maxBowlerOversCtrl.text.trim();
        if (maxBowlerText.isNotEmpty) {
          final mb = int.tryParse(maxBowlerText);
          if (mb == null || mb < 1 || mb > overs) {
            return '${s.maxOversPerBowler}: enter a value between 1 and $overs.';
          }
        }
        return null;
      default:
        return null;
    }
  }

  String? _validateAll(PclStrings s) {
    for (final idx in [0, 1, 3]) {
      final err = _validateStep(idx, s);
      if (err != null) return err;
    }
    return null;
  }

  void _goToStep(int target, PclStrings s) {
    if (target <= _step) {
      setState(() {
        _error = null;
        _step = target;
      });
      return;
    }
    for (int idx = _step; idx < target; idx++) {
      final err = _validateStep(idx, s);
      if (err != null) {
        setState(() {
          _step = idx;
          _error = err;
        });
        return;
      }
    }
    setState(() {
      _error = null;
      _step = target;
    });
  }

  List<String> _parsedVenues() => _venuesCtrl.text
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList(growable: false);

  Map<String, dynamic> _buildRulesJson() {
    final map = <String, dynamic>{
      'competitionStructure': _competitionStructure,
      'superOverOnTie': _superOverOnTie,
    };
    final pp = int.tryParse(_powerplayCtrl.text.trim());
    if (pp != null) map['powerplayOvers'] = pp;
    final mb = int.tryParse(_maxBowlerOversCtrl.text.trim());
    if (mb != null) map['maxOversPerBowler'] = mb;
    return map;
  }

  List<String> _defaultPermissionKeys() {
    final available = ref.read(permissionsProvider).valueOrNull;
    if (available == null || available.isEmpty) {
      return _fallbackDefaultAdminPerms;
    }
    final availableSet = available.map((p) => p.key).toSet();
    final filtered =
        _fallbackDefaultAdminPerms.where(availableSet.contains).toList();
    return filtered.isNotEmpty ? filtered : [available.first.key];
  }

  Future<void> _submit(PclStrings s) async {
    final validationErr = _validateAll(s);
    if (validationErr != null) {
      setState(() => _error = validationErr);
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    final client = ref.read(apiClientProvider);
    final name = _nameCtrl.text.trim();
    final organizer = _organizerCtrl.text.trim();
    final desc = _descCtrl.text.trim();
    final logoUrl = _logoUrlCtrl.text.trim();
    final coverUrl = _coverUrlCtrl.text.trim();
    final venues = _parsedVenues();
    final overs = int.parse(_oversCtrl.text.trim());
    final rules = _buildRulesJson();

    try {
      if (isEditMode) {
        final tid = widget.tournamentId!;
        await client.updateTournament(
          tournamentId: tid,
          name: name,
          organizerName: organizer.isNotEmpty ? organizer : null,
          description: desc.isNotEmpty ? desc : null,
          logoUrl: logoUrl.isNotEmpty ? logoUrl : null,
          coverImageUrl: coverUrl.isNotEmpty ? coverUrl : null,
          startDate: _startDate,
          endDate: _endDate,
          venues: venues.isNotEmpty ? venues : null,
          defaultOvers: overs,
          rulesJson: rules,
        );

        if (_status != _initialStatus || _isPublic != _initialIsPublic) {
          await client.updateTournamentStatus(
            tournamentId: tid,
            status: _status,
            isPublic: _isPublic,
          );
          _initialStatus = _status;
          _initialIsPublic = _isPublic;
        }

        final admins = ref.read(adminsProvider).valueOrNull ?? const [];
        final defaultKeys = _defaultPermissionKeys();
        for (final admin in admins) {
          if (admin.role != UserRole.tournamentAdmin) continue;
          final wasActive = _initialAdminActiveById[admin.id] ?? false;
          final nowActive = _selectedAdminIds.contains(admin.id);
          if (wasActive == nowActive) continue;

          if (nowActive) {
            final existingKeys = _initialAdminKeysById[admin.id] ?? const [];
            await client.assignTournamentPermissions(
              tournamentId: tid,
              userId: admin.id,
              isActive: true,
              permissionKeys:
                  existingKeys.isNotEmpty ? existingKeys : defaultKeys,
            );
            _initialAdminActiveById[admin.id] = true;
          } else {
            final existingKeys = _initialAdminKeysById[admin.id] ?? const [];
            await client.assignTournamentPermissions(
              tournamentId: tid,
              userId: admin.id,
              isActive: false,
              permissionKeys: existingKeys,
            );
            _initialAdminActiveById[admin.id] = false;
          }
        }

        ref.invalidate(tournamentsProvider);
        ref.invalidate(adminsProvider);
        ref.invalidate(tournamentDetailProvider(tid));
        ref.invalidate(platformMetricsProvider);
        ref.invalidate(auditProvider);
      } else {
        if (_createdTournamentId == null) {
          final created = await client.createTournament(
            name: name,
            slug: _slugCtrl.text.trim(),
            organizerName: organizer.isNotEmpty ? organizer : null,
            description: desc.isNotEmpty ? desc : null,
            defaultOvers: overs,
            startDate: _startDate,
            endDate: _endDate,
            venues: venues.isNotEmpty ? venues : null,
            format: _format,
            defaultInningsCount: _inningsCount,
            rulesJson: rules,
          );
          _createdTournamentId = created.id;
          ref.invalidate(tournamentsProvider);
        }

        final tid = _createdTournamentId!;
        if (logoUrl.isNotEmpty || coverUrl.isNotEmpty) {
          await client.updateTournament(
            tournamentId: tid,
            logoUrl: logoUrl.isNotEmpty ? logoUrl : null,
            coverImageUrl: coverUrl.isNotEmpty ? coverUrl : null,
          );
        }

        if (_isPublic || _status != TournamentStatus.upcoming) {
          await client.updateTournamentStatus(
            tournamentId: tid,
            status: _status,
            isPublic: _isPublic,
          );
        }

        if (_selectedAdminIds.isNotEmpty) {
          final defaultKeys = _defaultPermissionKeys();
          for (final adminId in _selectedAdminIds) {
            await client.assignTournamentPermissions(
              tournamentId: tid,
              userId: adminId,
              isActive: true,
              permissionKeys: defaultKeys,
            );
          }
        }

        ref.invalidate(tournamentsProvider);
        ref.invalidate(adminsProvider);
        ref.invalidate(platformMetricsProvider);
        ref.invalidate(auditProvider);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(s.saved)),
        );
        context.pop(true);
      }
    } on PclApiException catch (err) {
      if (mounted) {
        setState(() => _error = err.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = s.connectionFailed);
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final todayUtc = DateTime.utc(now.year, now.month, now.day);
    final initial = isStart
        ? (_startDate ?? todayUtc)
        : (_endDate ?? _startDate ?? todayUtc);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null || !mounted) return;
    final normalized = DateTime.utc(picked.year, picked.month, picked.day);
    setState(() {
      if (isStart) {
        _startDate = normalized;
      } else {
        _endDate = normalized;
      }
    });
  }

  String _formatDate(DateTime? dt) {
    if (dt == null) return '—';
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  @override
  Widget build(BuildContext context) {
    final s = PclStrings.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final adminsAsync = ref.watch(adminsProvider);

    adminsAsync.whenData(_hydrateAdmins);

    final detailAsync = isEditMode
        ? ref.watch(tournamentDetailProvider(widget.tournamentId!))
        : null;

    if (detailAsync != null) {
      detailAsync.whenData(_hydrateFromDetail);
    }

    final stepLabels = [
      s.wizardStepInfo,
      s.wizardStepBrand,
      s.wizardStepFormat,
      s.wizardStepRules,
      s.wizardStepAdmins,
      s.wizardStepReview,
    ];
    final stepTitles = [
      s.wizardStepInfoTitle,
      s.wizardStepBrandTitle,
      s.wizardStepFormatTitle,
      s.wizardStepRulesTitle,
      s.wizardStepAdminsTitle,
      s.wizardStepReviewTitle,
    ];

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isEditMode ? s.editTournament : s.createTournament,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              'Step ${_step + 1} of 6 · ${stepTitles[_step]}',
              style: PclTheme.tabular(
                theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ) ??
                    const TextStyle(fontSize: 12),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: isDark ? s.lightMode : s.darkMode,
            icon: Icon(
              isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
            onPressed: () {
              ref.read(themeModeProvider.notifier).state =
                  isDark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
        ],
      ),
      body: detailAsync != null && detailAsync.isLoading && !_hydratedDetail
          ? Padding(
              padding: const EdgeInsets.all(PclSpacing.pageMargin),
              child: Column(
                children: const [
                  PclSkeletonCard(height: 56, structured: false),
                  SizedBox(height: PclSpacing.md),
                  PclSkeletonCard(height: 220, structured: true),
                ],
              ),
            )
          : detailAsync != null && detailAsync.hasError && !_hydratedDetail
              ? Padding(
                  padding: const EdgeInsets.all(PclSpacing.pageMargin),
                  child: PclErrorBanner(
                    title: s.editTournament,
                    message: detailAsync.error.toString(),
                    retryLabel: s.retry,
                    onRetry: () => ref.invalidate(
                      tournamentDetailProvider(widget.tournamentId!),
                    ),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        PclSpacing.pageMargin,
                        PclSpacing.sm,
                        PclSpacing.pageMargin,
                        PclSpacing.sm,
                      ),
                      child: PclWizardStepBar(
                        steps: stepLabels,
                        currentIndex: _step,
                        onStepSelected: (idx) => _goToStep(idx, s),
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: PclSpacing.pageMargin,
                          vertical: PclSpacing.xs,
                        ),
                        child: PclErrorBanner(message: _error!),
                      ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(PclSpacing.pageMargin),
                        child: _buildStepCard(s, adminsAsync),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(
                        PclSpacing.pageMargin,
                        PclSpacing.sm,
                        PclSpacing.pageMargin,
                        PclSpacing.lg,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surface,
                        border: Border(
                          top: BorderSide(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                      ),
                      child: SafeArea(
                        top: false,
                        child: Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: (_step == 0 || _submitting)
                                    ? null
                                    : () => setState(() {
                                          _error = null;
                                          _step -= 1;
                                        }),
                                child: Text(s.previous),
                              ),
                            ),
                            const SizedBox(width: PclSpacing.sm),
                            Expanded(
                              child: FilledButton(
                                onPressed: _submitting
                                    ? null
                                    : () {
                                        if (_step < 5) {
                                          _goToStep(_step + 1, s);
                                        } else {
                                          _submit(s);
                                        }
                                      },
                                child: _submitting
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: PclColors.darkBackground,
                                        ),
                                      )
                                    : Text(
                                        _step == 5
                                            ? (isEditMode
                                                ? s.saveTournament
                                                : s.createTournament)
                                            : s.nextStep,
                                      ),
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

  Widget _buildStepCard(
    PclStrings s,
    AsyncValue<List<AdminSummary>> adminsAsync,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(PclSpacing.lg),
        child: switch (_step) {
          0 => _buildStepInfo(s, theme),
          1 => _buildStepBrand(s, theme, scheme),
          2 => _buildStepFormat(s, theme, scheme),
          3 => _buildStepRules(s, theme),
          4 => _buildStepAdmins(s, theme, scheme, adminsAsync),
          _ => _buildStepReview(s, theme, scheme, adminsAsync),
        },
      ),
    );
  }

  Widget _buildStepInfo(PclStrings s, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step 1: ${s.wizardStepInfoTitle}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        TextField(
          controller: _nameCtrl,
          onChanged: (v) {
            if (!isEditMode && !_slugManuallyEdited) {
              _slugCtrl.text = _slugify(v);
            }
          },
          decoration: InputDecoration(
            labelText: s.tournamentName,
            hintText: 'PCL Winter T20 Challenge',
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        TextField(
          controller: _slugCtrl,
          readOnly: isEditMode,
          enabled: !isEditMode,
          onChanged: (_) => _slugManuallyEdited = true,
          decoration: InputDecoration(
            labelText: s.slug,
            hintText: 'pcl-2026',
            helperText: isEditMode ? 'Immutable after creation' : null,
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        TextField(
          controller: _organizerCtrl,
          decoration: InputDecoration(
            labelText: s.organizer,
            hintText: 'Projonmo Sports Foundation',
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        Row(
          children: [
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(PclRadii.base),
                onTap: () => _pickDate(isStart: true),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: s.startDate,
                    suffixIcon: _startDate != null
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () => setState(() => _startDate = null),
                          )
                        : const Icon(Icons.calendar_today_outlined, size: 18),
                  ),
                  child: Text(
                    _formatDate(_startDate),
                    style: PclTheme.tabular(
                      theme.textTheme.bodyMedium ?? const TextStyle(),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: PclSpacing.sm),
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(PclRadii.base),
                onTap: () => _pickDate(isStart: false),
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: s.endDate,
                    suffixIcon: _endDate != null
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () => setState(() => _endDate = null),
                          )
                        : const Icon(Icons.calendar_today_outlined, size: 18),
                  ),
                  child: Text(
                    _formatDate(_endDate),
                    style: PclTheme.tabular(
                      theme.textTheme.bodyMedium ?? const TextStyle(),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: PclSpacing.md),
        TextField(
          controller: _venuesCtrl,
          decoration: InputDecoration(
            labelText: s.venues,
            hintText: s.venuesHint,
          ),
        ),
      ],
    );
  }

  Widget _buildStepBrand(PclStrings s, ThemeData theme, ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step 2: ${s.wizardStepBrandTitle}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        Container(
          height: 112,
          width: double.infinity,
          decoration: BoxDecoration(
            color: PclColors.deepNavy,
            borderRadius: BorderRadius.circular(PclRadii.md),
            border: Border.all(color: scheme.outlineVariant),
          ),
          padding: const EdgeInsets.all(PclSpacing.md),
          child: Row(
            children: [
              const PclBrandCrest(size: 52),
              const SizedBox(width: PclSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _nameCtrl.text.trim().isEmpty
                          ? s.tournamentName
                          : _nameCtrl.text.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _organizerCtrl.text.trim().isEmpty
                          ? 'PCL Official Tournament'
                          : _organizerCtrl.text.trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: PclColors.darkOnSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        TextField(
          controller: _descCtrl,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: s.description,
            hintText: 'Official season summary and format highlights',
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        TextField(
          controller: _logoUrlCtrl,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: s.logoUrl,
            hintText: 'https://cdn.example.com/logo.png',
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        TextField(
          controller: _coverUrlCtrl,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: s.coverImageUrl,
            hintText: 'https://cdn.example.com/banner.png',
          ),
        ),
      ],
    );
  }

  Widget _buildStepFormat(PclStrings s, ThemeData theme, ColorScheme scheme) {
    final currentOvers = int.tryParse(_oversCtrl.text.trim()) ?? 20;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step 3: ${s.wizardStepFormatTitle}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        Row(
          children: [
            Expanded(
              child: _PresetTile(
                title: 'T20 League',
                subtitle: '20 ${s.overs}',
                selected: currentOvers == 20,
                onTap: () => setState(() {
                  _oversCtrl.text = '20';
                  _powerplayCtrl.text = '6';
                  _maxBowlerOversCtrl.text = '4';
                }),
              ),
            ),
            const SizedBox(width: PclSpacing.sm),
            Expanded(
              child: _PresetTile(
                title: 'T10 / Custom',
                subtitle: '10 ${s.overs}',
                selected: currentOvers == 10,
                onTap: () => setState(() {
                  _oversCtrl.text = '10';
                  _powerplayCtrl.text = '3';
                  _maxBowlerOversCtrl.text = '2';
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: PclSpacing.md),
        DropdownButtonFormField<String>(
          initialValue: _competitionStructure,
          decoration: InputDecoration(
            labelText: s.formatLabel,
            helperText: isEditMode ? 'Format is fixed after creation' : null,
          ),
          items: [
            DropdownMenuItem(
              value: 'GROUP_KNOCKOUT',
              child: Text(s.formatGroupKnockout),
            ),
            DropdownMenuItem(
              value: 'ROUND_ROBIN',
              child: Text(s.formatRoundRobin),
            ),
            DropdownMenuItem(
              value: 'DIRECT_KNOCKOUT',
              child: Text(s.formatKnockout),
            ),
          ],
          onChanged: isEditMode
              ? null
              : (v) {
                  if (v != null) setState(() => _competitionStructure = v);
                },
        ),
        const SizedBox(height: PclSpacing.md),
        DropdownButtonFormField<int>(
          initialValue: _inningsCount,
          decoration: InputDecoration(
            labelText: s.inningsCount,
            helperText: isEditMode ? 'Immutable after creation' : null,
          ),
          items: const [1, 2, 4]
              .map((n) => DropdownMenuItem(value: n, child: Text('$n')))
              .toList(),
          onChanged: isEditMode
              ? null
              : (v) {
                  if (v != null) setState(() => _inningsCount = v);
                },
        ),
      ],
    );
  }

  Widget _buildStepRules(PclStrings s, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step 4: ${s.wizardStepRulesTitle}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        TextField(
          controller: _oversCtrl,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: '${s.defaultOvers} (1-100)',
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _powerplayCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.powerplayOvers),
              ),
            ),
            const SizedBox(width: PclSpacing.sm),
            Expanded(
              child: TextField(
                controller: _maxBowlerOversCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: s.maxOversPerBowler),
              ),
            ),
          ],
        ),
        const SizedBox(height: PclSpacing.md),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.superOverOnTie),
          value: _superOverOnTie,
          onChanged: (v) => setState(() => _superOverOnTie = v),
        ),
      ],
    );
  }

  Widget _buildStepAdmins(
    PclStrings s,
    ThemeData theme,
    ColorScheme scheme,
    AsyncValue<List<AdminSummary>> adminsAsync,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step 5: ${s.wizardStepAdminsTitle}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: PclSpacing.xs),
        Text(
          s.assignAdmins,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        adminsAsync.when(
          loading: () => const PclSkeletonCard(height: 88, structured: true),
          error: (e, _) => PclErrorBanner(
            message: e.toString(),
            retryLabel: s.retry,
            onRetry: () => ref.invalidate(adminsProvider),
          ),
          data: (admins) {
            final tAdmins = admins
                .where((a) => a.role == UserRole.tournamentAdmin)
                .toList(growable: false);
            if (tAdmins.isEmpty) {
              return PclEmptyState(
                compact: true,
                icon: Icons.admin_panel_settings_outlined,
                title: s.noAdmins,
                message: s.noTournamentAdminsFound,
              );
            }
            return Column(
              children: tAdmins.map((admin) {
                final checked = _selectedAdminIds.contains(admin.id);
                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: checked,
                  activeColor: PclColors.primaryGreen,
                  title: Text(
                    admin.fullName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(admin.email),
                  onChanged: (val) {
                    setState(() {
                      if (val == true) {
                        _selectedAdminIds.add(admin.id);
                      } else {
                        _selectedAdminIds.remove(admin.id);
                      }
                    });
                  },
                );
              }).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _buildStepReview(
    PclStrings s,
    ThemeData theme,
    ColorScheme scheme,
    AsyncValue<List<AdminSummary>> adminsAsync,
  ) {
    final admins = adminsAsync.valueOrNull ?? const <AdminSummary>[];
    final selectedNames = admins
        .where((a) => _selectedAdminIds.contains(a.id))
        .map((a) => a.fullName)
        .join(', ');
    final venuesText = _parsedVenues().join(', ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Step 6: ${s.wizardStepReviewTitle}',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: PclSpacing.md),
        _ReviewRow(label: s.tournamentName, value: _nameCtrl.text.trim()),
        _ReviewRow(label: s.slug, value: _slugCtrl.text.trim()),
        _ReviewRow(
          label: s.organizer,
          value: _organizerCtrl.text.trim().isEmpty
              ? '—'
              : _organizerCtrl.text.trim(),
        ),
        _ReviewRow(
          label: '${s.startDate} / ${s.endDate}',
          value: '${_formatDate(_startDate)} → ${_formatDate(_endDate)}',
        ),
        _ReviewRow(
          label: s.venues,
          value: venuesText.isEmpty ? '—' : venuesText,
        ),
        _ReviewRow(
          label: s.defaultOvers,
          value: '${_oversCtrl.text.trim()} ${s.overs} · $_inningsCount inn',
        ),
        _ReviewRow(
          label: s.assignAdmins,
          value: selectedNames.isEmpty ? s.noAdminsAssigned : selectedNames,
        ),
        const Divider(height: PclSpacing.xl),
        DropdownButtonFormField<TournamentStatus>(
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Status'),
          items: (isEditMode
                  ? TournamentStatus.values
                  : [TournamentStatus.upcoming, TournamentStatus.ongoing])
              .map(
                (st) => DropdownMenuItem(
                  value: st,
                  child: Text(switch (st) {
                    TournamentStatus.upcoming => s.statusUpcoming,
                    TournamentStatus.ongoing => s.statusOngoing,
                    TournamentStatus.completed => s.statusCompleted,
                    TournamentStatus.archived => s.statusArchived,
                  }),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) setState(() => _status = v);
          },
        ),
        const SizedBox(height: PclSpacing.sm),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(s.publishTournament),
          value: _isPublic,
          onChanged: (v) => setState(() => _isPublic = v),
        ),
      ],
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.35)
          : scheme.surface,
      borderRadius: BorderRadius.circular(PclRadii.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(PclRadii.md),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(PclSpacing.md),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(PclRadii.md),
            border: Border.all(
              color: selected ? PclColors.primaryGreen : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 4,
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: PclSpacing.sm),
          Expanded(
            flex: 6,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
