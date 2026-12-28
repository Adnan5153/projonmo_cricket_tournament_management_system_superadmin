import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pcl_api_client/pcl_api_client.dart';
import 'package:pcl_domain/pcl_domain.dart';

/// Default Android emulator loopback to host NestJS API (`PORT=3001`).
/// Configurable in Platform Settings for physical devices or staging servers.
const String kDefaultApiBaseUrl = 'http://10.0.2.2:3001';

final apiBaseUrlProvider = StateProvider<String>((ref) => kDefaultApiBaseUrl);

final themeModeProvider = StateProvider<ThemeMode>((ref) => ThemeMode.dark);

final localeProvider = StateProvider<Locale>((ref) => const Locale('en'));

class PlatformPrefs {
  const PlatformPrefs({
    this.platformName = 'PCL — Projonmo Cricket League',
    this.platformTagline = 'Every Run. Every Wicket. Every Moment.',
  });

  final String platformName;
  final String platformTagline;

  PlatformPrefs copyWith({String? platformName, String? platformTagline}) {
    return PlatformPrefs(
      platformName: platformName ?? this.platformName,
      platformTagline: platformTagline ?? this.platformTagline,
    );
  }
}

final platformPrefsProvider = StateProvider<PlatformPrefs>((ref) => const PlatformPrefs());

final Provider<PclApiClient> apiClientProvider = Provider<PclApiClient>((ref) {
  final client = PclApiClient(
    baseUrl: ref.read(apiBaseUrlProvider),
    onSessionExpired: () => ref.read(authProvider.notifier).handleSessionExpired(),
  );
  ref.listen<String>(apiBaseUrlProvider, (_, next) => client.setBaseUrl(next));
  return client;
});

class AuthState {
  const AuthState({this.user, this.isLoading = false, this.errorMessage});
  final AuthenticatedUser? user;
  final bool isLoading;
  final String? errorMessage;

  bool get isAuthenticated => user != null && user!.role == UserRole.superAdmin;
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._client) : super(const AuthState());
  final PclApiClient _client;

  Future<bool> login(String email, String password) async {
    state = const AuthState(isLoading: true);
    try {
      final session = await _client.login(email: email.trim(), password: password);
      if (session.user.role != UserRole.superAdmin) {
        await _client.logout();
        state = const AuthState(
          errorMessage: 'Only Super Admin accounts can sign in to this app.',
        );
        return false;
      }
      state = AuthState(user: session.user);
      return true;
    } on PclApiException catch (err) {
      state = AuthState(errorMessage: err.message);
      return false;
    } catch (_) {
      state = const AuthState(errorMessage: 'Unable to reach backend API.');
      return false;
    }
  }

  Future<void> logout() async {
    try {
      await _client.logout();
    } catch (_) {}
    state = const AuthState();
  }

  void handleSessionExpired() {
    if (state.isAuthenticated || state.isLoading) {
      state = const AuthState();
    }
  }
}

final StateNotifierProvider<AuthNotifier, AuthState> authProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(ref.watch(apiClientProvider));
});

final tournamentsProvider = FutureProvider.autoDispose<List<TournamentSummary>>((ref) async {
  if (!ref.watch(authProvider).isAuthenticated) return const [];
  return ref.watch(apiClientProvider).listTournaments();
});

final tournamentDetailProvider =
    FutureProvider.autoDispose.family<Map<String, dynamic>, String>((ref, id) async {
  if (!ref.watch(authProvider).isAuthenticated) return const {};
  return ref.watch(apiClientProvider).getTournament(id);
});

final adminsProvider = FutureProvider.autoDispose<List<AdminSummary>>((ref) async {
  if (!ref.watch(authProvider).isAuthenticated) return const [];
  return ref.watch(apiClientProvider).listAdmins();
});

final permissionsProvider = FutureProvider.autoDispose<List<PermissionItem>>((ref) async {
  if (!ref.watch(authProvider).isAuthenticated) return const [];
  return ref.watch(apiClientProvider).listPermissions();
});

final auditProvider = FutureProvider.autoDispose<List<AuditEventSummary>>((ref) async {
  if (!ref.watch(authProvider).isAuthenticated) return const [];
  return ref.watch(apiClientProvider).listAuditEvents(page: 1, limit: 30);
});

class PlatformMetrics {
  const PlatformMetrics({
    this.liveMatches = 0,
    this.totalTeams = 0,
    this.totalPlayers = 0,
    this.totalMatches = 0,
    this.teamCountsByTournament = const {},
    this.matchCountsByTournament = const {},
  });

  final int liveMatches;
  final int totalTeams;
  final int totalPlayers;
  final int totalMatches;
  final Map<String, int> teamCountsByTournament;
  final Map<String, int> matchCountsByTournament;
}

final platformMetricsProvider = FutureProvider.autoDispose<PlatformMetrics>((ref) async {
  if (!ref.watch(authProvider).isAuthenticated) return const PlatformMetrics();
  final tournaments = await ref.watch(tournamentsProvider.future);
  if (tournaments.isEmpty) return const PlatformMetrics();
  final client = ref.watch(apiClientProvider);

  var liveMatches = 0;
  var totalTeams = 0;
  var totalMatches = 0;
  var fallbackPlayers = 0;
  final seenPlayerIds = <String>{};
  final teamCounts = <String, int>{};
  final matchCounts = <String, int>{};

  const batchSize = 4;
  for (var i = 0; i < tournaments.length; i += batchSize) {
    final end = (i + batchSize < tournaments.length) ? i + batchSize : tournaments.length;
    final batch = tournaments.sublist(i, end);
    await Future.wait(
      batch.map((t) async {
        var tTeams = t.teamCount;
        var tMatches = t.matchCount;

        try {
          final teams = await client.listTournamentTeams(t.id);
          tTeams = teams.length;
          for (final rawTeam in teams) {
            if (rawTeam is Map<String, dynamic>) {
              final roster = rawTeam['roster'];
              if (roster is List) {
                for (final entry in roster) {
                  if (entry is Map<String, dynamic>) {
                    final playerObj = entry['player'];
                    final pid = (entry['playerId'] ??
                            (playerObj is Map ? playerObj['id'] : null))
                        as String?;
                    if (pid != null && pid.isNotEmpty) {
                      seenPlayerIds.add(pid);
                    } else {
                      fallbackPlayers++;
                    }
                  } else {
                    fallbackPlayers++;
                  }
                }
              } else {
                final countMap = rawTeam['_count'];
                if (countMap is Map<String, dynamic>) {
                  final rCount = (countMap['roster'] as num?)?.toInt() ??
                      (countMap['rosterEntries'] as num?)?.toInt() ??
                      (countMap['players'] as num?)?.toInt() ??
                      0;
                  fallbackPlayers += rCount;
                }
              }
            }
          }
        } catch (_) {
          tTeams = t.teamCount;
        }

        try {
          final matches = await client.listTournamentMatches(t.id);
          tMatches = matches.length;
          for (final rawMatch in matches) {
            if (rawMatch is Map<String, dynamic> &&
                (rawMatch['status'] as String?) == 'LIVE') {
              liveMatches++;
            }
          }
        } catch (_) {
          tMatches = t.matchCount;
        }

        teamCounts[t.id] = tTeams;
        matchCounts[t.id] = tMatches;
        totalTeams += tTeams;
        totalMatches += tMatches;
      }),
    );
  }

  return PlatformMetrics(
    liveMatches: liveMatches,
    totalTeams: totalTeams,
    totalPlayers: seenPlayerIds.length + fallbackPlayers,
    totalMatches: totalMatches,
    teamCountsByTournament: Map.unmodifiable(teamCounts),
    matchCountsByTournament: Map.unmodifiable(matchCounts),
  );
});
