import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pcl_api_client/pcl_api_client.dart';
import 'package:pcl_design_system/pcl_design_system.dart';
import 'package:pcl_domain/pcl_domain.dart';
import 'package:pcl_localization/pcl_localization.dart';
import 'package:pcl_super_admin/app.dart';
import 'package:pcl_super_admin/features/admins/create_admin_screen.dart';
import 'package:pcl_super_admin/features/admins/permission_management_screen.dart';
import 'package:pcl_super_admin/features/more/more_screen.dart';
import 'package:pcl_super_admin/features/more/platform_settings_screen.dart';
import 'package:pcl_super_admin/features/tournaments/tournament_wizard_screen.dart';
import 'package:pcl_super_admin/state/app_providers.dart';

class _FakeAuthNotifier extends AuthNotifier {
  _FakeAuthNotifier(super.client, {AuthenticatedUser? user}) {
    state = AuthState(user: user);
  }
}

class _FakePclApiClient extends PclApiClient {
  _FakePclApiClient() : super(baseUrl: 'http://localhost:3001');

  int createTournamentCalls = 0;
  int updateTournamentCalls = 0;
  int updateStatusCalls = 0;
  int createAdminCalls = 0;
  int assignPermCalls = 0;
  bool failNextAssignPerm = false;
  bool failNextUpdateTournament = false;

  final List<({String tournamentId, String userId, bool isActive, List<String> keys, String? reason})>
      recordedPermissionAssignments = [];

  @override
  Future<TournamentSummary> createTournament({
    required String name,
    required String slug,
    String? organizerName,
    String? description,
    int defaultOvers = 20,
    DateTime? startDate,
    DateTime? endDate,
    List<String>? venues,
    String? format,
    int? defaultInningsCount,
    Map<String, dynamic>? rulesJson,
  }) async {
    createTournamentCalls++;
    return TournamentSummary(
      id: 't-created-1',
      name: name,
      slug: slug,
      status: TournamentStatus.upcoming,
      isPublic: false,
      defaultOvers: defaultOvers,
      organizerName: organizerName,
      description: description,
    );
  }

  @override
  Future<TournamentSummary> updateTournament({
    required String tournamentId,
    String? name,
    String? description,
    String? organizerName,
    String? logoUrl,
    String? coverImageUrl,
    DateTime? startDate,
    DateTime? endDate,
    List<String>? venues,
    int? defaultOvers,
    Map<String, dynamic>? rulesJson,
  }) async {
    updateTournamentCalls++;
    if (failNextUpdateTournament) {
      failNextUpdateTournament = false;
      throw const PclApiException(statusCode: 500, message: 'Simulated patch failure');
    }
    return TournamentSummary(
      id: tournamentId,
      name: name ?? 'Updated',
      slug: 'updated',
      status: TournamentStatus.upcoming,
      isPublic: false,
      defaultOvers: defaultOvers ?? 20,
    );
  }

  @override
  Future<TournamentSummary> updateTournamentStatus({
    required String tournamentId,
    required TournamentStatus status,
    required bool isPublic,
  }) async {
    updateStatusCalls++;
    return TournamentSummary(
      id: tournamentId,
      name: 'Updated',
      slug: 'updated',
      status: status,
      isPublic: isPublic,
      defaultOvers: 20,
    );
  }

  @override
  Future<AdminSummary> createAdmin({
    required String email,
    required String fullName,
    required String password,
  }) async {
    createAdminCalls++;
    return AdminSummary(
      id: 'adm-created-1',
      email: email,
      fullName: fullName,
      role: UserRole.tournamentAdmin,
      status: UserStatus.active,
    );
  }

  @override
  Future<void> assignTournamentPermissions({
    required String tournamentId,
    required String userId,
    required bool isActive,
    required List<String> permissionKeys,
    String? reason,
  }) async {
    assignPermCalls++;
    if (failNextAssignPerm) {
      failNextAssignPerm = false;
      throw const PclApiException(statusCode: 500, message: 'Simulated assign failure');
    }
    recordedPermissionAssignments.add((
      tournamentId: tournamentId,
      userId: userId,
      isActive: isActive,
      keys: List<String>.from(permissionKeys),
      reason: reason,
    ));
  }
}

const _superAdminUser = AuthenticatedUser(
  id: 'sa-1',
  email: 'sa@pcl.local',
  fullName: 'PCL Owner',
  role: UserRole.superAdmin,
);

final _sampleTournaments = [
  const TournamentSummary(
    id: 't-1',
    name: 'PCL Season 4',
    slug: 'pcl-s4',
    status: TournamentStatus.ongoing,
    isPublic: true,
    defaultOvers: 20,
    organizerName: 'Projonmo Sports',
    teamCount: 8,
    matchCount: 14,
  ),
];

final _sampleAdmins = [
  const AdminSummary(
    id: 'sa-1',
    email: 'sa@pcl.local',
    fullName: 'PCL Owner',
    role: UserRole.superAdmin,
    status: UserStatus.active,
  ),
  const AdminSummary(
    id: 'ta-1',
    email: 'rafiq@pcl.local',
    fullName: 'Rafiqul Islam',
    role: UserRole.tournamentAdmin,
    status: UserStatus.active,
    assignments: [
      TournamentAssignmentSummary(
        id: 'asgn-1',
        tournamentId: 't-1',
        isActive: true,
        permissionKeys: ['scoring.record', 'fixtures.manage'],
      ),
    ],
  ),
];

final _samplePermissions = [
  const PermissionItem(
    id: 'p-1',
    key: 'tournament.edit',
    description: 'Edit assigned tournament metadata and rules',
  ),
  const PermissionItem(
    id: 'p-2',
    key: 'scoring.record',
    description: 'Record ball-by-ball deliveries and wickets',
  ),
  const PermissionItem(
    id: 'p-3',
    key: 'fixtures.manage',
    description: 'Create, edit, and reschedule fixtures',
  ),
  const PermissionItem(
    id: 'p-4',
    key: 'commentary.manage',
    description: 'Create, edit, and publish EN/BN commentary',
  ),
];

double _contrastRatio(Color a, Color b) {
  final l1 = a.computeLuminance();
  final l2 = b.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

Widget _wrapStandalone(
  Widget child, {
  List<Override> overrides = const [],
  ThemeMode themeMode = ThemeMode.dark,
  Locale locale = const Locale('en'),
}) {
  return ProviderScope(
    overrides: [
      themeModeProvider.overrideWith((ref) => themeMode),
      localeProvider.overrideWith((ref) => locale),
      ...overrides,
    ],
    child: Consumer(
      builder: (context, ref, _) => MaterialApp(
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
        home: child,
      ),
    ),
  );
}

void main() {
  testWidgets('defaults to /login gate when kRequireSuperAdminAuth is true and hides Log out when signed out',
      (tester) async {
    expect(kRequireSuperAdminAuth, isTrue);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(ref.watch(apiClientProvider)),
          ),
        ],
        child: const PclSuperAdminApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PCL Platform Control'), findsOneWidget);
    expect(find.text('Sign In to Super Admin'), findsOneWidget);
    expect(find.text('Log out'), findsNothing);
    expect(find.text('Sign Out'), findsNothing);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('More and Platform Settings hide Log out / Sign Out when signed out', (tester) async {
    await tester.pumpWidget(
      _wrapStandalone(
        const Scaffold(body: MoreScreen()),
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(ref.watch(apiClientProvider)),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Log out'), findsNothing);

    await tester.pumpWidget(
      _wrapStandalone(
        const PlatformSettingsScreen(),
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(ref.watch(apiClientProvider)),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign Out'), findsNothing);
  });

  testWidgets('shows approved 4-tab nav when signed in as Super Admin and supports EN/BN toggle',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(ref.watch(apiClientProvider), user: _superAdminUser),
          ),
          tournamentsProvider.overrideWith((ref) async => const []),
          platformMetricsProvider.overrideWith((ref) async => const PlatformMetrics()),
          adminsProvider.overrideWith((ref) async => const []),
          permissionsProvider.overrideWith((ref) async => const []),
          auditProvider.overrideWith((ref) async => const []),
        ],
        child: const PclSuperAdminApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Tournaments'), findsWidgets);
    expect(find.text('Admins'), findsWidgets);
    expect(find.text('More'), findsOneWidget);

    // Toggle EN -> BN via PclHeaderActions pill
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();

    expect(find.text('সংক্ষিপ্ত'), findsOneWidget);
    expect(find.text('টুর্নামেন্ট'), findsWidgets);
    expect(find.text('অ্যাডমিন'), findsWidgets);
    expect(find.text('আরও'), findsOneWidget);
  });

  testWidgets('R3.3: Tournaments shows single primary CTA on empty and filter-empty states (no FAB)',
      (tester) async {
    // Empty state
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(ref.watch(apiClientProvider), user: _superAdminUser),
          ),
          tournamentsProvider.overrideWith((ref) async => const []),
          platformMetricsProvider.overrideWith((ref) async => const PlatformMetrics()),
          adminsProvider.overrideWith((ref) async => const []),
          permissionsProvider.overrideWith((ref) async => const []),
          auditProvider.overrideWith((ref) async => const []),
        ],
        child: const PclSuperAdminApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Tournaments'));
    await tester.pumpAndSettle();

    expect(find.text('No tournaments yet'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Create Tournament'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    // Second render with non-empty data -> FAB visible; filter-empty -> FAB hidden + Clear filters shown
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(ref.watch(apiClientProvider), user: _superAdminUser),
          ),
          tournamentsProvider.overrideWith((ref) async => _sampleTournaments),
          platformMetricsProvider.overrideWith((ref) async => const PlatformMetrics()),
          adminsProvider.overrideWith((ref) async => _sampleAdmins),
          permissionsProvider.overrideWith((ref) async => _samplePermissions),
          auditProvider.overrideWith((ref) async => const []),
        ],
        child: const PclSuperAdminApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Tournaments'));
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('PCL Season 4'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nonexistent-league');
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Clear filters'), findsOneWidget);
  });

  testWidgets('R3.3: Admins shows single primary CTA on empty and filter-empty states (no FAB)',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(ref.watch(apiClientProvider), user: _superAdminUser),
          ),
          tournamentsProvider.overrideWith((ref) async => const []),
          platformMetricsProvider.overrideWith((ref) async => const PlatformMetrics()),
          adminsProvider.overrideWith((ref) async => const []),
          permissionsProvider.overrideWith((ref) async => const []),
          auditProvider.overrideWith((ref) async => const []),
        ],
        child: const PclSuperAdminApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Admins'));
    await tester.pumpAndSettle();

    expect(find.text('No administrators found'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Add Admin'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);

    // Second render with non-empty data -> FAB visible; filter-empty -> FAB hidden
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(ref.watch(apiClientProvider), user: _superAdminUser),
          ),
          tournamentsProvider.overrideWith((ref) async => _sampleTournaments),
          platformMetricsProvider.overrideWith((ref) async => const PlatformMetrics()),
          adminsProvider.overrideWith((ref) async => _sampleAdmins),
          permissionsProvider.overrideWith((ref) async => _samplePermissions),
          auditProvider.overrideWith((ref) async => const []),
        ],
        child: const PclSuperAdminApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'Admins'));
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('Rafiqul Islam'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'zzz-no-match');
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Clear filters'), findsOneWidget);
  });

  testWidgets('R3.4: More has NO Theme/Language/Backend API URL rows while Platform Settings has them',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(ref.watch(apiClientProvider), user: _superAdminUser),
          ),
          tournamentsProvider.overrideWith((ref) async => const []),
          platformMetricsProvider.overrideWith((ref) async => const PlatformMetrics()),
          adminsProvider.overrideWith((ref) async => const []),
          permissionsProvider.overrideWith((ref) async => const []),
          auditProvider.overrideWith((ref) async => const []),
        ],
        child: const PclSuperAdminApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(NavigationDestination, 'More'));
    await tester.pumpAndSettle();

    expect(find.text('Activity Logs'), findsOneWidget);
    expect(find.text('Platform Settings'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
    expect(find.text('Theme'), findsNothing);
    expect(find.text('Language'), findsNothing);
    expect(find.text('Backend API URL'), findsNothing);

    await tester.tap(find.text('Platform Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Theme'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Backend API URL'), findsOneWidget);
  });

  testWidgets('R3.2: Dark Mode 6-step TournamentWizardScreen renders high-contrast step pills and validates steps',
      (tester) async {
    final fakeClient = _FakePclApiClient();

    // Verify Dark Mode contrast of PclStepCircleBadge / PclWizardStepBar tokens
    final activeDark = PclStepCircleBadge.resolveColors(
      brightness: Brightness.dark,
      active: true,
      completed: false,
    );
    final inactiveDark = PclStepCircleBadge.resolveColors(
      brightness: Brightness.dark,
      active: false,
      completed: false,
    );
    expect(_contrastRatio(activeDark.fg, activeDark.bg), greaterThanOrEqualTo(4.5));
    expect(_contrastRatio(inactiveDark.fg, inactiveDark.bg), greaterThanOrEqualTo(4.5));

    await tester.pumpWidget(
      _wrapStandalone(
        const TournamentWizardScreen(),
        themeMode: ThemeMode.dark,
        overrides: [
          apiClientProvider.overrideWithValue(fakeClient),
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(fakeClient, user: _superAdminUser),
          ),
          adminsProvider.overrideWith((ref) async => _sampleAdmins),
          permissionsProvider.overrideWith((ref) async => _samplePermissions),
          tournamentsProvider.overrideWith((ref) async => _sampleTournaments),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PclWizardStepBar), findsOneWidget);
    expect(find.text('1. Info'), findsOneWidget);
    expect(find.text('2. Brand'), findsOneWidget);
    expect(find.text('3. Format'), findsOneWidget);
    expect(find.text('4. Rules'), findsOneWidget);
    expect(find.text('5. Admins'), findsOneWidget);
    expect(find.text('6. Review'), findsOneWidget);

    // Validation prevents advancing with empty name
    await tester.tap(find.text('Next Step'));
    await tester.pumpAndSettle();
    expect(find.textContaining('min 3 characters'), findsOneWidget);

    // Fill valid Step 1 and advance through Steps 2 -> 6
    await tester.enterText(
      find.widgetWithText(TextField, 'Tournament Name'),
      'Dhaka Premier T20',
    );
    await tester.pumpAndSettle();

    for (int step = 0; step < 5; step++) {
      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();
    }

    expect(find.text('Step 6: Review & Submit'), findsOneWidget);

    // Simulate partial failure on PATCH/status -> retry skips duplicate POST
    fakeClient.failNextUpdateTournament = true;
    // Go back to Step 2 and set logoUrl so PATCH is exercised
    await tester.tap(find.text('2. Brand'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Logo URL'),
      'https://cdn.example.com/logo.png',
    );
    await tester.tap(find.text('6. Review'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Create Tournament'));
    await tester.pumpAndSettle();

    expect(fakeClient.createTournamentCalls, 1);
    expect(fakeClient.updateTournamentCalls, 1);
    expect(find.text('Simulated patch failure'), findsOneWidget);

    // Retry submit -> POST is skipped (still 1), PATCH retries and succeeds
    await tester.tap(find.widgetWithText(FilledButton, 'Create Tournament'));
    await tester.pumpAndSettle();

    expect(fakeClient.createTournamentCalls, 1);
    expect(fakeClient.updateTournamentCalls, 2);
  });

  testWidgets('CreateAdminScreen validates password/confirm and skips duplicate POST on partial retry',
      (tester) async {
    final fakeClient = _FakePclApiClient()..failNextAssignPerm = true;

    await tester.pumpWidget(
      _wrapStandalone(
        const CreateAdminScreen(),
        overrides: [
          apiClientProvider.overrideWithValue(fakeClient),
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(fakeClient, user: _superAdminUser),
          ),
          tournamentsProvider.overrideWith((ref) async => _sampleTournaments),
          permissionsProvider.overrideWith((ref) async => _samplePermissions),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Full Name'),
      'Tariqul Hasan',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Email'),
      'tariq@pcl.local',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Password (min 10)'),
      'short',
    );
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create Administrator'));
    await tester.tap(find.widgetWithText(FilledButton, 'Create Administrator'));
    await tester.pumpAndSettle();

    expect(find.text('Password must be at least 10 characters'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Password (min 10)'),
      'StrongPass123!',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Confirm Password'),
      'StrongPass123!',
    );
    // Select tournament assignment
    await tester.tap(find.text('PCL Season 4'));
    await tester.pumpAndSettle();

    // First attempt fails on PUT assignment after POST succeeds
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create Administrator'));
    await tester.tap(find.widgetWithText(FilledButton, 'Create Administrator'));
    await tester.pumpAndSettle();

    expect(fakeClient.createAdminCalls, 1);
    expect(fakeClient.assignPermCalls, 1);
    expect(find.text('Simulated assign failure'), findsOneWidget);

    // Retry skips POST /admins and finishes PUT
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Create Administrator'));
    await tester.tap(find.widgetWithText(FilledButton, 'Create Administrator'));
    await tester.pumpAndSettle();

    expect(fakeClient.createAdminCalls, 1);
    expect(fakeClient.assignPermCalls, 2);
  });

  testWidgets('PermissionManagementScreen filters to Tournament Admins only, pre-populates, and saves',
      (tester) async {
    final fakeClient = _FakePclApiClient();

    await tester.pumpWidget(
      _wrapStandalone(
        const PermissionManagementScreen(),
        overrides: [
          apiClientProvider.overrideWithValue(fakeClient),
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(fakeClient, user: _superAdminUser),
          ),
          adminsProvider.overrideWith((ref) async => _sampleAdmins),
          tournamentsProvider.overrideWith((ref) async => _sampleTournaments),
          permissionsProvider.overrideWith((ref) async => _samplePermissions),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // Super Admin is excluded from Administrator dropdown
    expect(find.text('PCL Owner (sa@pcl.local)'), findsNothing);
    expect(find.text('Rafiqul Islam (rafiq@pcl.local)'), findsOneWidget);

    // Pre-populated permissions from ta-1 assignment
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save Permissions'));
    await tester.tap(find.widgetWithText(FilledButton, 'Save Permissions'));
    await tester.pumpAndSettle();

    expect(fakeClient.recordedPermissionAssignments.length, 1);
    final saved = fakeClient.recordedPermissionAssignments.first;
    expect(saved.userId, 'ta-1');
    expect(saved.tournamentId, 't-1');
    expect(saved.isActive, isTrue);
    expect(saved.keys, containsAll(['scoring.record', 'fixtures.manage']));
  });

  testWidgets('TournamentWizardScreen Edit Mode locks immutable fields and preserves existing permissionKeys when unchecking admin',
      (tester) async {
    final fakeClient = _FakePclApiClient();

    await tester.pumpWidget(
      _wrapStandalone(
        const TournamentWizardScreen(tournamentId: 't-1'),
        overrides: [
          apiClientProvider.overrideWithValue(fakeClient),
          authProvider.overrideWith(
            (ref) => _FakeAuthNotifier(fakeClient, user: _superAdminUser),
          ),
          tournamentDetailProvider('t-1').overrideWith(
            (ref) async => {
              'id': 't-1',
              'name': 'PCL Season 4',
              'slug': 'pcl-s4',
              'organizerName': 'Projonmo Sports',
              'defaultOvers': 20,
              'defaultInningsCount': 2,
              'format': 'GROUP_KNOCKOUT_FINAL',
              'status': 'ONGOING',
              'isPublic': true,
              'venuesJson': ['Mirpur Stadium'],
            },
          ),
          adminsProvider.overrideWith((ref) async => _sampleAdmins),
          permissionsProvider.overrideWith((ref) async => _samplePermissions),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Edit Tournament'), findsOneWidget);
    final slugField = tester.widget<TextField>(find.widgetWithText(TextField, 'Slug'));
    expect(slugField.readOnly, isTrue);
    expect(slugField.enabled, isFalse);

    // Go to Step 5 (Admins), uncheck Rafiqul Islam, then go to Step 6 and save
    await tester.tap(find.text('5. Admins'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rafiqul Islam'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('6. Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save Tournament'));
    await tester.pumpAndSettle();

    expect(fakeClient.createTournamentCalls, 0);
    expect(fakeClient.updateTournamentCalls, 1);
    expect(fakeClient.recordedPermissionAssignments.length, 1);
    final diffed = fakeClient.recordedPermissionAssignments.first;
    expect(diffed.userId, 'ta-1');
    expect(diffed.isActive, isFalse);
    expect(diffed.keys, ['scoring.record', 'fixtures.manage']);
  });
}
