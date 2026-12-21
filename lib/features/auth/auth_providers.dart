import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser, AuthState;

import '../../data/providers/repository_providers.dart';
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

  Future<void> signOut() async {
    if (state.isLoading) {
      return;
    }
    state = const AuthActionState(isLoading: true);
    try {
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
  }
}

final authControllerProvider =
    NotifierProvider<AuthControllerNotifier, AuthActionState>(
      AuthControllerNotifier.new,
    );
