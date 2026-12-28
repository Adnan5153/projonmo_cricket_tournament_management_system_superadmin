import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

/// Approved `More` tab (ADR C-02): houses Activity Logs, Platform Settings,
/// and conditional Sign Out without duplicating Theme/Language/API URL rows (R3.4).
class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = PclStrings.of(context);
    final auth = ref.watch(authProvider);
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? PclColors.primaryGreen : PclColors.primary40;

    return ListView(
      padding: const EdgeInsets.all(PclSpacing.pageMargin),
      children: [
        if (auth.user != null) ...[
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: PclSpacing.lg,
                vertical: PclSpacing.xs,
              ),
              leading: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: PclColors.deepNavy,
                  shape: BoxShape.circle,
                  border: Border.all(color: PclColors.primaryGreen, width: 1.5),
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.verified_user_rounded,
                  color: PclColors.primaryGreen,
                  size: 22,
                ),
              ),
              title: Text(
                auth.user!.fullName,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${auth.user!.email} · ${s.superAdminRole}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5),
              ),
            ),
          ),
          const SizedBox(height: PclSpacing.md),
        ],
        Card(
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.history_rounded, color: accentColor),
                title: Text(
                  s.activityLogs,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  s.immutableAuditTrail,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/activity-log'),
              ),
              Divider(height: 1, color: scheme.outlineVariant),
              ListTile(
                leading: Icon(Icons.tune_rounded, color: accentColor),
                title: Text(
                  s.platformSettings,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  s.globalConfiguration,
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/settings'),
              ),
            ],
          ),
        ),
        if (auth.isAuthenticated) ...[
          const SizedBox(height: PclSpacing.lg),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: PclColors.error.withValues(alpha: 0.45)),
              foregroundColor: PclColors.error,
            ),
            icon: const Icon(Icons.logout_rounded, color: PclColors.error),
            label: Text(
              s.logout,
              style: const TextStyle(
                color: PclColors.error,
                fontWeight: FontWeight.w700,
              ),
            ),
            onPressed: () async {
              final confirmed = await PclDialogs.confirm(
                context,
                title: s.logout,
                message: 'Sign out of PCL Super Admin?',
                confirmLabel: s.logout,
                cancelLabel: s.cancel,
                destructive: true,
              );
              if (confirmed) await ref.read(authProvider.notifier).logout();
            },
          ),
        ],
      ],
    );
  }
}
