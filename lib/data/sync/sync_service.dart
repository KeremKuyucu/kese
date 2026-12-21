import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_providers.dart';
import '../local/repositories/drift_budget_repository.dart';
import '../local/repositories/drift_cpi_repository.dart';
import '../local/repositories/drift_expense_repository.dart';
import '../local/repositories/drift_subscription_repository.dart';
import '../providers/repository_providers.dart';
import '../remote/supabase_remote_datasource.dart';

enum SyncPhase { idle, syncing, synced, error }

@immutable
class SyncState {
  const SyncState({
    this.phase = SyncPhase.idle,
    this.lastSyncedAt,
    this.errorMessage,
    this.pendingChanges = 0,
  });

  final SyncPhase phase;
  final DateTime? lastSyncedAt;
  final String? errorMessage;
  final int pendingChanges;

  bool get isSyncing => phase == SyncPhase.syncing;

  SyncState copyWith({
    SyncPhase? phase,
    DateTime? lastSyncedAt,
    String? errorMessage,
    bool clearError = false,
    int? pendingChanges,
  }) {
    return SyncState(
      phase: phase ?? this.phase,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      pendingChanges: pendingChanges ?? this.pendingChanges,
    );
  }
}

/// Push-then-pull synchronization engine between Drift (SQLite) and Supabase.
class SyncService {
  SyncService({
    required DriftExpenseRepository expenseRepository,
    required DriftSubscriptionRepository subscriptionRepository,
    required DriftBudgetRepository budgetRepository,
    required DriftCpiRepository cpiRepository,
    required RemoteDataSource remoteDataSource,
    required this._isAuthenticated,
    DateTime Function()? clock,
  }) : _expenseRepo = expenseRepository,
       _subscriptionRepo = subscriptionRepository,
       _budgetRepo = budgetRepository,
       _cpiRepo = cpiRepository,
       _remote = remoteDataSource,
       _clock = clock ?? DateTime.now;

  final DriftExpenseRepository _expenseRepo;
  final DriftSubscriptionRepository _subscriptionRepo;
  final DriftBudgetRepository _budgetRepo;
  final DriftCpiRepository _cpiRepo;
  final RemoteDataSource _remote;
  final bool Function() _isAuthenticated;
  final DateTime Function() _clock;

  bool _isSyncing = false;
  bool _needsResync = false;

  Future<SyncResult> synchronize() async {
    if (!_isAuthenticated()) {
      return const SyncResult(succeeded: false, skippedUnauthenticated: true);
    }
    if (_isSyncing) {
      _needsResync = true;
      return const SyncResult(succeeded: true, skippedAlreadyRunning: true);
    }

    _isSyncing = true;
    try {
      do {
        _needsResync = false;
        await _pushExpenses();
        await _pushSubscriptions();
        await _pushBudgets();
        await _pullAll();
      } while (_needsResync && _isAuthenticated());

      return SyncResult(succeeded: true, syncedAt: _clock());
    } catch (error) {
      final remaining = await _countPending();
      return SyncResult(
        succeeded: false,
        errorMessage: _friendlyError(error),
        pendingChanges: remaining,
      );
    } finally {
      _isSyncing = false;
    }
  }

  Future<void> _pushExpenses() async {
    final pending = await _expenseRepo.getUnsyncedExpenses();
    for (final expense in pending) {
      if (expense.isDeleted) {
        await _remote.deleteExpense(expense.id);
        await _expenseRepo.purgeDeleted(expense.id);
      } else {
        await _remote.upsertExpense(expense);
        await _expenseRepo.markSynced(expense.id);
      }
    }
  }

  Future<void> _pushSubscriptions() async {
    final pending = await _subscriptionRepo.getUnsyncedSubscriptions();
    for (final sub in pending) {
      if (sub.isDeleted) {
        await _remote.deleteSubscription(sub.id);
        await _subscriptionRepo.purgeDeleted(sub.id);
      } else {
        await _remote.upsertSubscription(sub);
        await _subscriptionRepo.markSynced(sub.id);
      }
    }
  }

  Future<void> _pushBudgets() async {
    final pending = await _budgetRepo.getUnsyncedBudgets();
    for (final budget in pending) {
      // `public.budgets` has `deleted_at`, so soft-deletes sync as tombstones.
      await _remote.upsertBudget(budget);
      await _budgetRepo.markSynced(budget.id);
    }
  }

  Future<void> _pullAll() async {
    final remoteExpenses = await _remote.fetchExpenses();
    await _expenseRepo.reconcileFromRemote(remoteExpenses);

    final remoteSubs = await _remote.fetchSubscriptions();
    await _subscriptionRepo.reconcileFromRemote(remoteSubs);

    final remoteBudgets = await _remote.fetchBudgets();
    await _budgetRepo.reconcileFromRemote(remoteBudgets);

    final remoteCpi = await _remote.fetchCpiIndices();
    await _cpiRepo.replaceAllFromRemote(remoteCpi);
  }

  Future<int> _countPending() async {
    final exp = await _expenseRepo.getUnsyncedExpenses();
    final sub = await _subscriptionRepo.getUnsyncedSubscriptions();
    final bud = await _budgetRepo.getUnsyncedBudgets();
    return exp.length + sub.length + bud.length;
  }

  String _friendlyError(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('network')) {
      return 'İnternet bağlantısı yok. Değişiklikler cihazda güvenle saklandı.';
    }
    return 'Senkronizasyon hatası: $error';
  }
}

@immutable
class SyncResult {
  const SyncResult({
    required this.succeeded,
    this.syncedAt,
    this.errorMessage,
    this.pendingChanges = 0,
    this.skippedUnauthenticated = false,
    this.skippedAlreadyRunning = false,
  });

  final bool succeeded;
  final DateTime? syncedAt;
  final String? errorMessage;
  final int pendingChanges;
  final bool skippedUnauthenticated;
  final bool skippedAlreadyRunning;
}

class SyncControllerNotifier extends Notifier<SyncState> {
  @override
  SyncState build() => const SyncState();

  /// Runs a full push-then-pull sync and returns the resulting [SyncResult].
  Future<SyncResult> syncNow() async {
    final service = ref.read(syncServiceProvider);
    if (service == null) {
      return const SyncResult(succeeded: false, skippedUnauthenticated: true);
    }
    final user = ref.read(currentUserProvider);
    if (user == null) {
      return const SyncResult(succeeded: false, skippedUnauthenticated: true);
    }

    state = state.copyWith(phase: SyncPhase.syncing, clearError: true);
    final result = await service.synchronize();

    if (result.skippedUnauthenticated || result.skippedAlreadyRunning) {
      return result;
    }

    if (result.succeeded) {
      state = SyncState(
        phase: SyncPhase.synced,
        lastSyncedAt: result.syncedAt ?? ref.read(nowProvider),
        pendingChanges: 0,
      );
    } else {
      state = state.copyWith(
        phase: SyncPhase.error,
        errorMessage: result.errorMessage,
        pendingChanges: result.pendingChanges,
      );
    }
    return result;
  }

  /// Fires a non-blocking background sync after a local Drift mutation.
  void syncSilently() {
    Future<void>.microtask(() async {
      await syncNow();
    });
  }
}

final syncControllerProvider =
    NotifierProvider<SyncControllerNotifier, SyncState>(
      SyncControllerNotifier.new,
    );
