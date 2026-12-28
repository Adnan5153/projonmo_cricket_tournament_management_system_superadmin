import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_localization/pcl_localization.dart';
import '../../state/app_providers.dart';

/// Approved 4-tab Super Admin shell (ADR C-02) with Stitch `EN/BN` + theme header.
class SuperAdminShell extends ConsumerWidget {
  const SuperAdminShell({super.key, required this.navigationShell});
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = PclStrings.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isBn = ref.watch(localeProvider).languageCode == 'bn';
    final scheme = Theme.of(context).colorScheme;
    final accentColor = isDark ? PclColors.primaryGreen : PclColors.primary40;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: PclSpacing.pageMargin,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: PclColors.deepNavy,
                borderRadius: BorderRadius.circular(PclRadii.md),
                border: Border.all(color: PclColors.primaryGreen, width: 1.25),
              ),
              alignment: Alignment.center,
              child: const Icon(
                Icons.admin_panel_settings_rounded,
                size: 20,
                color: PclColors.primaryGreen,
              ),
            ),
            const SizedBox(width: PclSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.superAdminRole,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      height: 1.15,
                      color: scheme.onSurface,
                    ),
                  ),
                  Text(
                    s.superAdminTitle,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: accentColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          PclHeaderActions(
            isBangla: isBn,
            isDark: isDark,
            onToggleLanguage: () {
              ref.read(localeProvider.notifier).state =
                  isBn ? const Locale('en') : const Locale('bn');
            },
            onToggleTheme: () {
              ref.read(themeModeProvider.notifier).state =
                  isDark ? ThemeMode.light : ThemeMode.dark;
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: scheme.outlineVariant),
        ),
      ),
      body: navigationShell,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: scheme.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: navigationShell.currentIndex,
          onDestinationSelected: (idx) => navigationShell.goBranch(
            idx,
            initialLocation: idx == navigationShell.currentIndex,
          ),
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.dashboard_outlined),
              selectedIcon: const Icon(Icons.dashboard_rounded),
              label: s.navOverview,
            ),
            NavigationDestination(
              icon: const Icon(Icons.emoji_events_outlined),
              selectedIcon: const Icon(Icons.emoji_events_rounded),
              label: s.navTournaments,
            ),
            NavigationDestination(
              icon: const Icon(Icons.group_outlined),
              selectedIcon: const Icon(Icons.group_rounded),
              label: s.navAdmins,
            ),
            NavigationDestination(
              icon: const Icon(Icons.more_horiz_rounded),
              selectedIcon: const Icon(Icons.menu_open_rounded),
              label: s.navMore,
            ),
          ],
        ),
      ),
    );
  }
}
