import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_localization/pcl_localization.dart';
import 'features/admins/admins_screen.dart';
import 'features/admins/create_admin_screen.dart';
import 'features/admins/permission_management_screen.dart';
import 'features/auth/login_screen.dart';
import 'features/more/more_screen.dart';
import 'features/more/platform_activity_log_screen.dart';
import 'features/more/platform_settings_screen.dart';
import 'features/overview/overview_screen.dart';
import 'features/shell/super_admin_shell.dart';
import 'features/tournaments/tournament_wizard_screen.dart';
import 'features/tournaments/tournaments_screen.dart';
import 'state/app_providers.dart';

/// Login gate enabled by default so Super Admin requires real sign-in against
/// the NestJS backend. (Pass `--dart-define=PCL_REQUIRE_AUTH=false` only for
/// offline UI preview.)
const bool kRequireSuperAdminAuth = bool.fromEnvironment('PCL_REQUIRE_AUTH', defaultValue: true);

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final _routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AuthState>(authProvider, (_, __) => refreshNotifier.refresh());

  final router = GoRouter(
    initialLocation: '/overview',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      if (!kRequireSuperAdminAuth) return null;
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;
      if (loc == '/splash') return null;
      final loggingIn = loc == '/login';
      if (!auth.isAuthenticated) return loggingIn ? null : '/login';
      if (loggingIn) return '/overview';
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, __) => const LoginScreen()),
      GoRoute(path: '/splash', builder: (_, __) => const _SplashPreviewScreen()),
      GoRoute(path: '/activity-log', builder: (_, __) => const PlatformActivityLogScreen()),
      GoRoute(path: '/settings', builder: (_, __) => const PlatformSettingsScreen()),
      GoRoute(path: '/tournaments/new', builder: (_, __) => const TournamentWizardScreen()),
      GoRoute(
        path: '/tournaments/:tournamentId/edit',
        builder: (_, state) => TournamentWizardScreen(
          tournamentId: state.pathParameters['tournamentId'],
        ),
      ),
      GoRoute(path: '/admins/new', builder: (_, __) => const CreateAdminScreen()),
      GoRoute(
        path: '/permissions',
        builder: (_, state) => PermissionManagementScreen(
          initialAdminId: state.uri.queryParameters['adminId'],
          initialTournamentId: state.uri.queryParameters['tournamentId'],
        ),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => SuperAdminShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [GoRoute(path: '/overview', builder: (_, __) => const OverviewScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/tournaments', builder: (_, __) => const TournamentsScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/admins', builder: (_, __) => const AdminsScreen())],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/more', builder: (_, __) => const MoreScreen())],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });
  return router;
});

class _SplashPreviewScreen extends ConsumerWidget {
  const _SplashPreviewScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = PclStrings.of(context);
    final prefs = ref.watch(platformPrefsProvider);
    final auth = ref.watch(authProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isBn = ref.watch(localeProvider).languageCode == 'bn';

    return PclSplashView(
      title: 'PCL',
      subtitle: prefs.platformName,
      seasonBadge: s.seasonBadge,
      tagline: prefs.platformTagline,
      footerText: s.splashFooter,
      showSpinner: false,
      continueLabel: s.enterMatchCenter,
      onContinue: () => context.go(
        auth.isAuthenticated || !kRequireSuperAdminAuth ? '/overview' : '/login',
      ),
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
    );
  }
}

class PclSuperAdminApp extends ConsumerWidget {
  const PclSuperAdminApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'PCL Super Admin',
      debugShowCheckedModeBanner: false,
      theme: PclTheme.light(),
      darkTheme: PclTheme.dark(),
      themeMode: ref.watch(themeModeProvider),
      locale: ref.watch(localeProvider),
      supportedLocales: PclLocalizationsDelegate.supportedLocales,
      localizationsDelegates: const [
        PclLocalizationsDelegate(),
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: ref.watch(_routerProvider),
    );
  }
}
