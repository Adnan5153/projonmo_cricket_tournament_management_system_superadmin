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
import 'package:pcl_super_admin/features/admins/admins_screen.dart';
import 'package:pcl_super_admin/features/more/platform_settings_screen.dart';
import 'package:pcl_super_admin/features/tournaments/tournament_wizard_screen.dart';
import 'package:pcl_super_admin/state/app_providers.dart';

double _channelLinear(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _luminance(Color color) =>
    0.2126 * _channelLinear(color.r) +
    0.7152 * _channelLinear(color.g) +
    0.0722 * _channelLinear(color.b);

double _contrastRatio(Color a, Color b) {
  final l1 = _luminance(a);
  final l2 = _luminance(b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

class _FakeApiClient extends PclApiClient {
  _FakeApiClient({
    required super.baseUrl,
    super.onSessionExpired,
    this.failLogin = false,
    this.tournamentsWithoutCount = false,
  });

  bool failLogin;
  bool tournamentsWithoutCount;
  bool expireOnListTournaments = false;

  @override
  Future<AuthSession> login({
    required String email,
    required String password,
  }) async {
    if (failLogin) {
      throw const PclApiException(
        statusCode: 401,
        message: 'Invalid credentials',
      );
    }
    const session = AuthSession(
      accessToken: 'access-123',
      refreshToken: 'refresh-token-value-over-20-chars',
      expiresInSeconds: 900,
      user: AuthenticatedUser(
        id: 'sa-1',
        email: 'sa@pcl.local',
        fullName: 'Super Admin',
        role: UserRole.superAdmin,
      ),
    );
    tokens.save(session);
    return session;
  }

  @override
  Future<void> logout() async {
    tokens.clear();
  }

  @override
  Future<Map<String, dynamic>> checkHealth() async => {'status': 'ok'};

  @override
  Future<List<TournamentSummary>> listTournaments() async {
    await Future<void>.microtask(() {});
    if (expireOnListTournaments) {
      tokens.clear();
      onSessionExpired?.call();
      throw const PclApiException(statusCode: 401, message: 'Unauthorized');
    }
    if (tournamentsWithoutCount) {
      // Exact TournamentsService.listForActor JSON shape (omits `_count`)
      return [
        TournamentSummary.fromJson({
          'id': 't-1',
          'name': 'PCL T20',
          'slug': 'pcl-t20',
          'status': 'ONGOING',
          'isPublic': true,
          'defaultOvers': 20,
        }),
        TournamentSummary.fromJson({
          'id': 't-2',
          'name': 'Broken Cup',
          'slug': 'broken-cup',
          'status': 'UPCOMING',
          'isPublic': false,
          'defaultOvers': 10,
        }),
      ];
    }
    return const [];
  }

  @override
  Future<List<dynamic>> listTournamentTeams(String tournamentId) async {
    if (tournamentId == 't-1') {
      return [
        {
          'id': 'team-1',
          'name': 'Dhaka',
          'roster': [
            {'id': 'r1', 'player': {'id': 'p-1', 'fullName': 'Player 1'}},
            {'id': 'r2', 'player': {'id': 'p-2', 'fullName': 'Player 2'}},
          ],
        },
        {
          'id': 'team-2',
          'name': 'Sylhet',
          'roster': [
            {'id': 'r3', 'player': {'id': 'p-2', 'fullName': 'Player 2'}},
            {'id': 'r4', 'player': {'id': 'p-3', 'fullName': 'Player 3'}},
          ],
        },
      ];
    }
    return [
      {'id': 'team-3', 'roster': []},
    ];
  }

  @override
  Future<List<dynamic>> listTournamentMatches(String tournamentId) async {
    if (tournamentId == 't-1') {
      return [
        {'id': 'm-1', 'status': 'LIVE'},
        {'id': 'm-2', 'status': 'COMPLETED'},
      ];
    }
    throw const PclApiException(statusCode: 500, message: 'Internal error');
  }

  @override
  Future<List<AdminSummary>> listAdmins() async => const [];

  @override
  Future<List<PermissionItem>> listPermissions() async => const [];

  @override
  Future<List<AuditEventSummary>> listAuditEvents({
    int page = 1,
    int limit = 25,
  }) async =>
      const [];
}

class _TestAuthNotifier extends AuthNotifier {
  _TestAuthNotifier(super.client, AuthenticatedUser user) {
    state = AuthState(user: user);
  }
}

Widget _wrapStandalone(
  Widget child, {
  List<Override> overrides = const [],
  ThemeMode themeMode = ThemeMode.dark,
}) {
  return ProviderScope(
    overrides: [
      themeModeProvider.overrideWith((ref) => themeMode),
      ...overrides,
    ],
    child: Consumer(
      builder: (context, ref, _) => MaterialApp(
        theme: PclTheme.light(),
        darkTheme: PclTheme.dark(),
        themeMode: ref.watch(themeModeProvider),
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
  group('Boundary & Contract Probes', () {
    testWidgets(
        'apiBaseUrlProvider change preserves auth session and PlatformSettings rejects invalid scheme',
        (tester) async {
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWith((ref) {
              final client = _FakeApiClient(
                baseUrl: ref.read(apiBaseUrlProvider),
                onSessionExpired: () =>
                    ref.read(authProvider.notifier).handleSessionExpired(),
              );
              ref.listen<String>(
                apiBaseUrlProvider,
                (_, next) => client.setBaseUrl(next),
              );
              return client;
            }),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return MaterialApp(
                theme: PclTheme.dark(),
                supportedLocales: PclLocalizationsDelegate.supportedLocales,
                localizationsDelegates: const [
                  PclLocalizationsDelegate(),
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                home: const PlatformSettingsScreen(),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      final ok = await container
          .read(authProvider.notifier)
          .login('sa@pcl.local', 'SuperSecret123');
      expect(ok, isTrue);
      final initialClient = container.read(apiClientProvider);

      // Update apiBaseUrlProvider with trailing slashes
      container.read(apiBaseUrlProvider.notifier).state = 'https://api.pcl.dev///';
      await tester.pump();

      expect(identical(container.read(apiClientProvider), initialClient), isTrue);
      expect(initialClient.baseUrl, 'https://api.pcl.dev');
      expect(initialClient.tokens.accessToken, 'access-123');
      expect(container.read(authProvider).isAuthenticated, isTrue);

      // Attempt invalid scheme in PlatformSettingsScreen
      final urlField = find.widgetWithText(TextField, 'http://10.0.2.2:3001');
      await tester.enterText(urlField, 'ftp://invalid.scheme');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Enter a valid http(s) URL'), findsOneWidget);
      expect(container.read(apiBaseUrlProvider), 'https://api.pcl.dev///');
      expect(container.read(authProvider).isAuthenticated, isTrue);

      // Saving a valid URL with trailing slash via PlatformSettingsScreen normalizes it and keeps session
      await tester.enterText(urlField, 'https://prod.pcl.dev///');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(container.read(apiBaseUrlProvider), 'https://prod.pcl.dev');
      expect(initialClient.baseUrl, 'https://prod.pcl.dev');
      expect(container.read(authProvider).isAuthenticated, isTrue);
    });

    testWidgets(
        'onSessionExpired clears auth state and routes cleanly from /tournaments to /login',
        (tester) async {
      late _FakeApiClient fakeClient;
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWith((ref) {
              fakeClient = _FakeApiClient(
                baseUrl: ref.read(apiBaseUrlProvider),
                onSessionExpired: () =>
                    ref.read(authProvider.notifier).handleSessionExpired(),
              );
              ref.listen<String>(
                apiBaseUrlProvider,
                (_, next) => fakeClient.setBaseUrl(next),
              );
              return fakeClient;
            }),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return const PclSuperAdminApp();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('PCL Platform Control'), findsOneWidget);

      await container
          .read(authProvider.notifier)
          .login('sa@pcl.local', 'SuperSecret123');
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);

      // Navigate to Tournaments tab, then simulate 401 refresh failure
      await tester.tap(find.widgetWithText(NavigationDestination, 'Tournaments'));
      await tester.pumpAndSettle();

      fakeClient.expireOnListTournaments = true;
      container.invalidate(tournamentsProvider);
      await tester.pumpAndSettle();

      expect(container.read(authProvider).isAuthenticated, isFalse);
      expect(fakeClient.tokens.accessToken, isNull);
      expect(find.text('PCL Platform Control'), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.text('Log out'), findsNothing);
    });

    test('Dark and Light Mode PclStepCircleBadge contrast math >= 4.5:1 for all states',
        () {
      for (final brightness in Brightness.values) {
        for (final state in [
          (active: true, completed: false),
          (active: false, completed: true),
          (active: false, completed: false),
        ]) {
          final c = PclStepCircleBadge.resolveColors(
            brightness: brightness,
            active: state.active,
            completed: state.completed,
          );
          expect(
            _contrastRatio(c.fg, c.bg),
            greaterThanOrEqualTo(4.5),
            reason: '$brightness $state failed WCAG AA contrast',
          );
        }
      }
    });
  });

  group('Empirically Probed Bug Regressions', () {
    test(
        'BUG: platformMetricsProvider computes liveMatches/teams/players/matches when GET /tournaments omits _count and tolerates partial 500',
        () async {
      final client = _FakeApiClient(
        baseUrl: 'http://localhost:3001',
        tournamentsWithoutCount: true,
      );

      final container = ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(client),
          authProvider.overrideWith(
            (ref) => _TestAuthNotifier(
              client,
              const AuthenticatedUser(
                id: 'sa-1',
                email: 'sa@pcl.local',
                fullName: 'SA',
                role: UserRole.superAdmin,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      final metrics = await container.read(platformMetricsProvider.future);
      expect(metrics.liveMatches, 1);
      expect(metrics.totalTeams, 3);
      expect(metrics.totalPlayers, 3);
      expect(metrics.totalMatches, 2);
      expect(metrics.teamCountsByTournament['t-1'], 2);
      expect(metrics.matchCountsByTournament['t-1'], 2);
    });

    testWidgets(
        'BUG: LoginScreen preserves typed email/password when login fails with 401',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiClientProvider.overrideWith(
              (ref) => _FakeApiClient(
                baseUrl: 'http://localhost:3001',
                failLogin: true,
              ),
            ),
          ],
          child: const PclSuperAdminApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'admin@pcl.local'),
        'wrong@pcl.local',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Enter password'),
        'WrongPass123',
      );
      await tester.tap(find.text('Sign In to Super Admin'));
      await tester.pumpAndSettle();

      expect(find.text('Invalid credentials'), findsWidgets);
      final emailField = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'admin@pcl.local'),
      );
      expect(emailField.controller?.text, 'wrong@pcl.local');
    });

    testWidgets(
        'BUG: AdminsScreen Details bottom sheet does not overflow on compact 412x480 viewport',
        (tester) async {
      tester.view.physicalSize = const Size(412, 480);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const admin = AdminSummary(
        id: 'ta-1',
        email: 'rafiq@pcl.local',
        fullName: 'Rafiqul Islam',
        role: UserRole.tournamentAdmin,
        status: UserStatus.active,
        assignments: [
          TournamentAssignmentSummary(
            id: 'a-1',
            tournamentId: 't-1',
            isActive: true,
            permissionKeys: [
              'tournament.edit',
              'teams.manage',
              'players.manage',
              'fixtures.manage',
              'scoring.record',
            ],
          ),
          TournamentAssignmentSummary(
            id: 'a-2',
            tournamentId: 't-2',
            isActive: true,
            permissionKeys: [
              'tournament.edit',
              'teams.manage',
              'players.manage',
              'fixtures.manage',
              'scoring.record',
            ],
          ),
        ],
      );

      await tester.pumpWidget(
        _wrapStandalone(
          const AdminsScreen(),
          overrides: [
            authProvider.overrideWith(
              (ref) => _TestAuthNotifier(
                _FakeApiClient(baseUrl: 'http://localhost:3001'),
                const AuthenticatedUser(
                  id: 'sa-1',
                  email: 'sa@pcl.local',
                  fullName: 'SA',
                  role: UserRole.superAdmin,
                ),
              ),
            ),
            adminsProvider.overrideWith((ref) async => [admin]),
            tournamentsProvider.overrideWith(
              (ref) async => const [
                TournamentSummary(
                  id: 't-1',
                  name: 'PCL Season 4',
                  slug: 'pcl-s4',
                  status: TournamentStatus.ongoing,
                  isPublic: true,
                  defaultOvers: 20,
                ),
                TournamentSummary(
                  id: 't-2',
                  name: 'PCL Winter Cup',
                  slug: 'pcl-winter',
                  status: TournamentStatus.upcoming,
                  isPublic: false,
                  defaultOvers: 20,
                ),
              ],
            ),
            permissionsProvider.overrideWith((ref) async => const []),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'BUG: TournamentWizardScreen Edit Mode allows selecting same calendar day for End Date when Start Date is UTC midnight',
        (tester) async {
      final client = _FakeApiClient(baseUrl: 'http://localhost:3001');
      await tester.pumpWidget(
        _wrapStandalone(
          const TournamentWizardScreen(tournamentId: 't-1'),
          overrides: [
            apiClientProvider.overrideWithValue(client),
            authProvider.overrideWith(
              (ref) => _TestAuthNotifier(
                client,
                const AuthenticatedUser(
                  id: 'sa-1',
                  email: 'sa@pcl.local',
                  fullName: 'SA',
                  role: UserRole.superAdmin,
                ),
              ),
            ),
            tournamentDetailProvider('t-1').overrideWith(
              (ref) async => {
                'id': 't-1',
                'name': 'PCL Season 4',
                'slug': 'pcl-s4',
                'defaultOvers': 20,
                'defaultInningsCount': 2,
                'format': 'GROUP_KNOCKOUT_FINAL',
                'status': 'UPCOMING',
                'isPublic': false,
                'startDate': '2027-01-15T00:00:00.000Z',
              },
            ),
            adminsProvider.overrideWith((ref) async => const []),
            permissionsProvider.overrideWith((ref) async => const []),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.calendar_today_outlined).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Next Step'));
      await tester.pumpAndSettle();

      expect(find.textContaining('must be on or after'), findsNothing);
      expect(find.text('Step 2: Branding & Media'), findsOneWidget);
    });
  });
}
