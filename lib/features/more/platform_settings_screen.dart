import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

/// Stitch screen: `platform_settings`.
class PlatformSettingsScreen extends ConsumerStatefulWidget {
  const PlatformSettingsScreen({super.key});

  @override
  ConsumerState<PlatformSettingsScreen> createState() =>
      _PlatformSettingsScreenState();
}

class _PlatformSettingsScreenState extends ConsumerState<PlatformSettingsScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _taglineCtrl;
  late final TextEditingController _urlCtrl;

  bool _savedBanner = false;
  String? _urlError;
  bool _testingConnection = false;
  bool? _connectionOk;
  String? _connectionMessage;

  @override
  void initState() {
    super.initState();
    final prefs = ref.read(platformPrefsProvider);
    _nameCtrl = TextEditingController(text: prefs.platformName);
    _taglineCtrl = TextEditingController(text: prefs.platformTagline);
    _urlCtrl = TextEditingController(text: ref.read(apiBaseUrlProvider));
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _taglineCtrl.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  String? _validateAndNormalizeUrl(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty) {
      return null;
    }
    return trimmed;
  }

  void _saveAll(PclStrings s) {
    final normalizedUrl = _validateAndNormalizeUrl(_urlCtrl.text);
    if (normalizedUrl == null) {
      setState(() {
        _urlError = s.invalidUrl;
        _savedBanner = false;
      });
      return;
    }

    final name = _nameCtrl.text.trim();
    final tagline = _taglineCtrl.text.trim();
    ref.read(platformPrefsProvider.notifier).state = PlatformPrefs(
      platformName: name.isEmpty ? 'PCL — Projonmo Cricket League' : name,
      platformTagline: tagline.isEmpty ? s.splashTagline : tagline,
    );
    ref.read(apiBaseUrlProvider.notifier).state = normalizedUrl;
    _urlCtrl.text = normalizedUrl;

    setState(() {
      _urlError = null;
      _savedBanner = true;
    });
  }

  Future<void> _testConnection(PclStrings s) async {
    final normalizedUrl = _validateAndNormalizeUrl(_urlCtrl.text);
    if (normalizedUrl == null) {
      setState(() {
        _urlError = s.invalidUrl;
        _connectionOk = false;
        _connectionMessage = s.invalidUrl;
      });
      return;
    }

    ref.read(apiBaseUrlProvider.notifier).state = normalizedUrl;
    _urlCtrl.text = normalizedUrl;

    setState(() {
      _urlError = null;
      _testingConnection = true;
      _connectionOk = null;
      _connectionMessage = null;
    });

    try {
      final health = await ref.read(apiClientProvider).checkHealth();
      if (!mounted) return;
      final status = (health['status'] ?? 'ok').toString();
      setState(() {
        _testingConnection = false;
        _connectionOk = true;
        _connectionMessage = '${s.connectionHealthy} ($status)';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _testingConnection = false;
        _connectionOk = false;
        _connectionMessage = '${s.connectionFailed}: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = PclStrings.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final themeMode = ref.watch(themeModeProvider);
    final locale = ref.watch(localeProvider);
    final auth = ref.watch(authProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.platformSettings,
              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              s.globalConfiguration,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: PclSpacing.pageMargin),
            child: FilledButton(
              onPressed: () => _saveAll(s),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(PclRadii.full),
                ),
              ),
              child: Text(s.save, style: const TextStyle(fontSize: 12.5)),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(PclSpacing.pageMargin),
        children: [
          if (_savedBanner) ...[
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
                    Icons.check_circle_rounded,
                    size: 18,
                    color: scheme.onPrimaryContainer,
                  ),
                  const SizedBox(width: PclSpacing.sm),
                  Expanded(
                    child: Text(
                      s.saved,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: PclSpacing.md),
          ],

          // Application Branding
          _SettingsSectionCard(
            title: s.applicationBranding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.platformName,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: scheme.surfaceContainerLow,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: PclSpacing.md),
                Text(
                  s.platformTagline,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                TextField(
                  controller: _taglineCtrl,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: scheme.surfaceContainerLow,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: PclSpacing.md),

          // Localization & Appearance
          _SettingsSectionCard(
            title: s.localizationAndAppearance,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.language,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      DropdownButtonFormField<String>(
                        key: ValueKey('lang_${locale.languageCode}'),
                        initialValue: locale.languageCode == 'bn' ? 'bn' : 'en',
                        isExpanded: true,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: scheme.surfaceContainerLow,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        items: const [
                          DropdownMenuItem(value: 'en', child: Text('English (EN)')),
                          DropdownMenuItem(value: 'bn', child: Text('বাংলা (BN)')),
                        ],
                        onChanged: (code) {
                          if (code != null) {
                            ref.read(localeProvider.notifier).state = Locale(code);
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: PclSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.theme,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      DropdownButtonFormField<ThemeMode>(
                        key: ValueKey('theme_${themeMode.name}'),
                        initialValue: themeMode,
                        isExpanded: true,
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: scheme.surfaceContainerLow,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 10,
                          ),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: ThemeMode.system,
                            child: Text(s.systemDefault),
                          ),
                          DropdownMenuItem(
                            value: ThemeMode.light,
                            child: Text(s.lightMode),
                          ),
                          DropdownMenuItem(
                            value: ThemeMode.dark,
                            child: Text(s.darkMode),
                          ),
                        ],
                        onChanged: (mode) {
                          if (mode != null) {
                            ref.read(themeModeProvider.notifier).state = mode;
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: PclSpacing.md),

          // Backend API URL + Test Connection
          _SettingsSectionCard(
            title: s.apiBaseUrl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _urlCtrl,
                  keyboardType: TextInputType.url,
                  decoration: InputDecoration(
                    hintText: kDefaultApiBaseUrl,
                    errorText: _urlError,
                    filled: true,
                    fillColor: scheme.surfaceContainerLow,
                    prefixIcon: const Icon(Icons.dns_outlined, size: 18),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
                const SizedBox(height: PclSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _testingConnection ? null : () => _testConnection(s),
                        icon: _testingConnection
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.health_and_safety_outlined, size: 18),
                        label: Text(s.testConnection),
                      ),
                    ),
                  ],
                ),
                if (_connectionMessage != null) ...[
                  const SizedBox(height: PclSpacing.sm),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: PclSpacing.md,
                      vertical: PclSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: (_connectionOk == true)
                          ? scheme.primaryContainer
                          : scheme.errorContainer,
                      borderRadius: BorderRadius.circular(PclRadii.base),
                    ),
                    child: Text(
                      _connectionMessage!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: (_connectionOk == true)
                            ? scheme.onPrimaryContainer
                            : scheme.onErrorContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: PclSpacing.md),

          // Notifications & Security (Truthful Backend TBD badges)
          Container(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(PclRadii.lg),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    PclSpacing.md,
                    PclSpacing.md,
                    PclSpacing.md,
                    PclSpacing.xs,
                  ),
                  child: Text(
                    s.notificationsAndSecurity,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _TruthfulFeatureRow(
                  title: 'Global Push Notifications',
                  subtitle: 'Match start, wickets, and final results',
                  badgeLabel: s.backendTbd,
                ),
                Divider(height: 1, color: scheme.outlineVariant),
                _TruthfulFeatureRow(
                  title: 'Enforce Admin 2FA',
                  subtitle: 'Require two-factor login for all admins',
                  badgeLabel: s.backendTbd,
                ),
              ],
            ),
          ),
          const SizedBox(height: PclSpacing.md),

          // Security Posture
          _SettingsSectionCard(
            title: s.securityPosture,
            child: Text(
              '• Self-hosted NestJS Auth (Argon2id + rotating refresh tokens)\n'
              '• Multi-tournament isolation enforced on PostgreSQL + API guards\n'
              '• Zero direct DB credentials in Flutter bundles',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.55,
              ),
            ),
          ),
          const SizedBox(height: PclSpacing.md),

          // Platform Information + Conditional Sign Out (R3.1)
          Container(
            padding: const EdgeInsets.all(PclSpacing.md),
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(PclRadii.lg),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${s.platformInfo} v0.1.0',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Multi-Organizer Engine',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (auth.isAuthenticated)
                  FilledButton(
                    onPressed: () async {
                      final confirmed = await PclDialogs.confirm(
                        context,
                        title: s.signOut,
                        message: 'Sign out of PCL Super Admin?',
                        confirmLabel: s.signOut,
                        cancelLabel: s.cancel,
                        destructive: true,
                      );
                      if (confirmed) {
                        await ref.read(authProvider.notifier).logout();
                      }
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: scheme.errorContainer,
                      foregroundColor: scheme.onErrorContainer,
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    child: Text(s.signOut, style: const TextStyle(fontSize: 12.5)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: PclSpacing.xl),
        ],
      ),
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: PclSpacing.sm),
          child,
        ],
      ),
    );
  }
}

class _TruthfulFeatureRow extends StatelessWidget {
  const _TruthfulFeatureRow({
    required this.title,
    required this.subtitle,
    required this.badgeLabel,
  });

  final String title;
  final String subtitle;
  final String badgeLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: PclSpacing.md,
        vertical: PclSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: PclSpacing.sm),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(PclRadii.full),
            ),
            child: Text(
              badgeLabel,
              style: TextStyle(
                color: scheme.onSecondaryContainer,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
