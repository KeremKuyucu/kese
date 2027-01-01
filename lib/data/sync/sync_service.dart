import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthRetryableFetchException;

import '../../core/telemetry/telemetry_service.dart';
import '../../core/theme/theme_provider.dart';
import '../../domain/models/account.dart';
import '../../domain/models/budget.dart';
import '../../domain/models/expense.dart';
import '../../domain/models/fund_lot.dart';
import '../../domain/models/income.dart';
import '../../domain/models/subscription.dart';
import '../../domain/models/transfer.dart';
import '../../features/auth/auth_providers.dart';
import '../local/repositories/drift_account_repository.dart';
import '../local/repositories/drift_budget_repository.dart';
import '../local/repositories/drift_cpi_repository.dart';
import '../local/repositories/drift_expense_repository.dart';
import '../local/repositories/drift_fund_lot_repository.dart';
import '../local/repositories/drift_income_repository.dart';
import '../local/repositories/drift_subscription_repository.dart';
import '../local/repositories/drift_transfer_repository.dart';
import '../providers/repository_providers.dart';
import '../remote/remote_table.dart';
import '../remote/supabase_remote_datasource.dart';
import 'conflict_rules.dart';
import 'sync_channel.dart';

enum SyncPhase { idle, syncing, synced, error }

@immutable
class SyncState {
  const SyncState({
    this.phase = SyncPhase.idle,
    this.lastSyncedAt,
    this.errorMessage,
    this.pendingChanges = 0,
    this.rejected = const [],
  });

  final SyncPhase phase;
  final DateTime? lastSyncedAt;
  final String? errorMessage;
  final int pendingChanges;

  /// Names of the records the server refused.
  final List<String> rejected;

  bool get isSyncing => phase == SyncPhase.syncing;

  SyncState copyWith({
    SyncPhase? phase,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
    int? pendingChanges,
    List<String>? rejected,
  }) {
    return SyncState(
      phase: phase ?? this.phase,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      pendingChanges: pendingChanges ?? this.pendingChanges,
      rejected: rejected ?? this.rejected,
    );
  }
}

/// How much work a sync does. Later values include the earlier ones.
enum SyncScope {
  /// Only sends local changes.
  push,

  /// Also downloads what changed on the server since the last time.
  changes,

  /// Downloads everything and drops what the server no longer has, which also
  /// catches rows removed directly in the database.
  full,
}

/// Push-then-pull synchronization engine between Drift (SQLite) and Supabase.
class SyncService {
  SyncService({
    required DriftExpenseRepository expenseRepository,
    required DriftIncomeRepository incomeRepository,
    required DriftAccountRepository accountRepository,
    required DriftTransferRepository transferRepository,
    required DriftFundLotRepository fundLotRepository,
    required DriftSubscriptionRepository subscriptionRepository,
    required DriftBudgetRepository budgetRepository,
    required DriftCpiRepository cpiRepository,
    required RemoteDataSource remoteDataSource,
    required this._isAuthenticated,
    DateTime Function()? clock,
  }) : _channels = [
         SyncChannel<Expense>(
           expenseRepository.synced,
           RemoteTables.expenses,
           remoteDataSource,
         ),
         SyncChannel<Income>(
           incomeRepository.synced,
           RemoteTables.incomes,
           remoteDataSource,
           rules: const IncomeConflictRules(),
         ),
         SyncChannel<Account>(
           accountRepository.synced,
           RemoteTables.accounts,
           remoteDataSource,
         ),
         SyncChannel<Transfer>(
           transferRepository.synced,
           RemoteTables.transfers,
           remoteDataSource,
         ),
         SyncChannel<FundLot>(
           fundLotRepository.synced,
           RemoteTables.fundLots,
           remoteDataSource,
         ),
         SyncChannel<Subscription>(
           subscriptionRepository.synced,
           RemoteTables.subscriptions,
           remoteDataSource,
         ),
         SyncChannel<Budget>(
           budgetRepository.synced,
           RemoteTables.budgets,
           remoteDataSource,
         ),
       ],
       _cpiRepo = cpiRepository,
       _remote = remoteDataSource,
       _clock = clock ?? DateTime.now;

  final List<SyncChannel> _channels;
  final DriftCpiRepository _cpiRepo;
  final RemoteDataSource _remote;
  final bool Function() _isAuthenticated;
  final DateTime Function() _clock;

  /// Inflation data changes once a month, so it is not asked for every time.
  static const Duration _cpiMaxAge = Duration(hours: 12);

  Future<SyncResult>? _running;

  /// Work asked for while a sync was already running.
  SyncScope? _queued;

  /// Counts the accounts used so far. A sync that started for an earlier one
  /// must not write anything any more.
  int _session = 0;

  /// Abandons the running sync, whose account is being signed out. Call this
  /// right before clearing its records: what is still on its way from the
  /// server is dropped, and the next account gets a sync of its own.
  void endSession() {
    _session++;
    _running = null;
    _queued = null;
  }

  /// Syncs as much as [scope] says. A call during a running sync is added to it
  /// and gets the same result.
  Future<SyncResult> synchronize({SyncScope scope = SyncScope.full}) {
    if (!_isAuthenticated()) {
      return Future.value(
        const SyncResult(succeeded: false, skippedUnauthenticated: true),
      );
    }
    final running = _running;
    if (running != null) {
      final queued = _queued;
      if (queued == null || scope.index > queued.index) {
        _queued = scope;
      }
      return running;
    }
    return _running = _run(scope);
  }

  Future<SyncResult> _run(SyncScope first) async {
    final session = _session;
    void checkActive() {
      if (session != _session) throw const _SessionEnded();
    }

    try {
      SyncScope? scope = first;
      while (scope != null && _isAuthenticated()) {
        _queued = null;
        await _syncOnce(scope, checkActive);
        checkActive();
        scope = _queued;
      }
      final rejected = [for (final c in _channels) ...c.rejectedLabels];
      return SyncResult(
        succeeded: true,
        syncedAt: _clock(),
        pendingChanges: rejected.length,
        rejected: rejected,
      );
    } catch (error, stackTrace) {
      // An error of an abandoned sync is no news for the next account either.
      if (session != _session) {
        return const SyncResult(succeeded: false, skippedUnauthenticated: true);
      }
      if (!_isConnectionError(error)) {
        unawaited(
          TelemetryService.sendError(
            event: 'sync_failed',
            error: error,
            stackTrace: stackTrace,
          ),
        );
      }
      return SyncResult(
        succeeded: false,
        errorMessage: _friendlyError(error),
        pendingChanges: await countPending(),
        rejected: [for (final c in _channels) ...c.rejectedLabels],
      );
    } finally {
      if (session == _session) {
        _running = null;
        _queued = null;
      }
    }
  }

  Future<void> _syncOnce(SyncScope scope, void Function() checkActive) async {
    final isFull = scope == SyncScope.full;
    for (final channel in _channels) {
      await channel.push(retryRejected: isFull, checkActive: checkActive);
    }
    if (scope == SyncScope.push) {
      return;
    }
    final now = _clock();
    for (final channel in _channels) {
      await channel.pull(isFull: isFull, now: now, checkActive: checkActive);
    }
    final cpiPulledAt = await _cpiRepo.lastPulledAt();
    if (isFull ||
        cpiPulledAt == null ||
        now.difference(cpiPulledAt).abs() > _cpiMaxAge) {
      final indices = await _remote.fetchCpiIndices();
      checkActive();
      await _cpiRepo.replaceAllFromRemote(indices, pulledAt: now);
    }
    if (isFull) {
      try {
        await _remote.purgeOldDeletions();
      } catch (error) {
        // Only housekeeping: the records themselves are already in step.
        debugPrint('Eski silinmiş kayıtlar temizlenemedi: $error');
      }
    }
  }

  /// Number of local changes that have not reached the server yet.
  Future<int> countPending() async {
    var count = 0;
    for (final channel in _channels) {
      count += await channel.countPending();
    }
    return count;
  }

  static bool _isOffline(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network');
  }

  /// Being offline, or a connection that broke off or was too slow.
  static bool _isConnectionError(Object error) =>
      error is ClientException ||
      error is TimeoutException ||
      error is AuthRetryableFetchException ||
      _isOffline(error);

  String _friendlyError(Object error) {
    if (_isOffline(error)) {
      return 'İnternet bağlantısı yok. Değişiklikler cihazda güvenle saklandı.';
    }
    debugPrint('Sync failed: $error');
    return 'Kayıtların eşitlenemedi ama telefonunda duruyor. '
        'Birazdan yeniden dene.';
  }
}

class _SessionEnded implements Exception {
  const _SessionEnded();
}

@immutable
class SyncResult {
  const SyncResult({
    required this.succeeded,
    this.syncedAt,
    this.errorMessage,
    this.pendingChanges = 0,
    this.skippedUnauthenticated = false,
    this.rejected = const [],
  });

  final bool succeeded;
  final DateTime? syncedAt;
  final String? errorMessage;
  final int pendingChanges;

  /// Nobody was signed in, or the account changed before the sync was done.
  final bool skippedUnauthenticated;

  /// Names of the records the server refused; the others were synced.
  final List<String> rejected;

  String? get rejectedMessage => rejected.isEmpty
      ? null
      : '${rejected.length} kayıt gönderilemedi: ${rejected.join(', ')}';
}

class SyncControllerNotifier extends Notifier<SyncState> {
  static const String _ownerKey = 'local_data_owner_id';
  static const Duration _resumeInterval = Duration(minutes: 1);

  DateTime? _lastPulledAt;

  @override
  SyncState build() => const SyncState();

  /// Removes the records of the account that was used until now.
  Future<void> clearLocalData() async {
    ref.read(syncServiceProvider)?.endSession();
    _lastPulledAt = null;
    state = const SyncState();
    await ref.read(appDatabaseProvider)?.clearRemoteCachedTables();
  }

  /// Clears cached records that belong to a different account, so they are
  /// neither shown to nor uploaded into the account that just signed in.
  Future<void> _claimLocalData(String userId) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (prefs == null) {
      return;
    }
    final owner = prefs.getString(_ownerKey);
    if (owner == userId) {
      return;
    }
    if (owner != null) {
      await clearLocalData();
    }
    await prefs.setString(_ownerKey, userId);
  }

  /// Runs a sync, a full one unless [scope] says otherwise.
  Future<SyncResult> syncNow({SyncScope scope = SyncScope.full}) async {
    final service = ref.read(syncServiceProvider);
    if (service == null) {
      return const SyncResult(succeeded: false, skippedUnauthenticated: true);
    }
    final user = ref.read(currentUserProvider);
    if (user == null) {
      return const SyncResult(succeeded: false, skippedUnauthenticated: true);
    }

    await _claimLocalData(user.id);
    state = state.copyWith(phase: SyncPhase.syncing, clearError: true);
    final result = await service.synchronize(scope: scope);

    if (result.skippedUnauthenticated) {
      return result;
    }

    if (result.succeeded) {
      if (scope != SyncScope.push) {
        _lastPulledAt = result.syncedAt;
      }
      state = SyncState(
        phase: SyncPhase.synced,
        lastSyncedAt: result.syncedAt ?? ref.read(nowProvider),
        pendingChanges: result.pendingChanges,
        rejected: result.rejected,
      );
    } else {
      state = state.copyWith(
        phase: SyncPhase.error,
        errorMessage: result.errorMessage,
        pendingChanges: result.pendingChanges,
        rejected: result.rejected,
      );
    }
    return result;
  }

  /// Starts a background sync, by default only sending what just changed here.
  void syncSilently({SyncScope scope = SyncScope.push}) {
    Future<void>.microtask(() async {
      await syncNow(scope: scope);
    });
  }

  /// Gets changes made elsewhere when the user returns to the app.
  void refreshOnResume() {
    final last = _lastPulledAt;
    if (last == null ||
        ref.read(clockProvider)().difference(last).abs() > _resumeInterval) {
      syncSilently(scope: SyncScope.changes);
    }
  }
}

final syncControllerProvider =
    NotifierProvider<SyncControllerNotifier, SyncState>(
      SyncControllerNotifier.new,
    );
