import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser, AuthState;

import '../../data/providers/repository_providers.dart';
import '../../data/sync/sync_service.dart';
import 'auth_service.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

final authServiceProvider = Provider<AuthService>((ref) {
  return SupabaseAuthService(ref.watch(supabaseClientProvider));
});

final authUserStreamProvider = StreamProvider<AuthUser?>((ref) {
  return ref.watch(authServiceProvider).watchAuthUser();
});

final currentUserProvider = Provider<AuthUser?>((ref) {
  final asyncUser = ref.watch(authUserStreamProvider);
  if (asyncUser.hasValue) {
    return asyncUser.value;
  }
  return ref.watch(authServiceProvider).currentUser;
});

@immutable
class AuthActionState {
  const AuthActionState({this.isLoading = false, this.errorMessage});

  final bool isLoading;
  final String? errorMessage;

  AuthActionState copyWith({
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthActionState(
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthControllerNotifier extends Notifier<AuthActionState> {
  @override
  AuthActionState build() => const AuthActionState();

  Future<void> signInWithGoogle() async {
    if (state.isLoading) {
      return;
    }
    state = const AuthActionState(isLoading: true);
    try {
      await ref.read(authServiceProvider).signInWithGoogle();
      state = const AuthActionState(isLoading: false);
    } catch (error) {
      state = AuthActionState(
        isLoading: false,
        errorMessage: 'Google ile giriş başlatılamadı: $error',
      );
    }
  }

  /// Signs out and clears the local cache.
  ///
  /// Local changes are uploaded first. When some cannot be uploaded (e.g.
  /// offline) and [discardPending] is false, nothing is cleared and the number
  /// of unsent changes is returned so the UI can ask. Returns 0 otherwise.
  Future<int> signOut({bool discardPending = false}) async {
    if (state.isLoading) {
      return 0;
    }
    state = const AuthActionState(isLoading: true);
    try {
      final syncService = ref.read(syncServiceProvider);
      if (!discardPending && syncService != null) {
        if (await syncService.countPending() > 0) {
          await ref
              .read(syncControllerProvider.notifier)
              .syncNow(scope: SyncScope.push);
        }
        final pending = await syncService.countPending();
        if (pending > 0) {
          state = const AuthActionState(isLoading: false);
          return pending;
        }
      }
      await ref.read(authServiceProvider).signOut();
      final db = ref.read(appDatabaseProvider);
      if (db != null) {
        await db.clearRemoteCachedTables();
      }
      state = const AuthActionState(isLoading: false);
    } catch (error) {
      state = AuthActionState(
        isLoading: false,
        errorMessage: 'Çıkış yapılırken hata oluştu: $error',
      );
    }
    return 0;
  }
}

final authControllerProvider =
    NotifierProvider<AuthControllerNotifier, AuthActionState>(
      AuthControllerNotifier.new,
    );
