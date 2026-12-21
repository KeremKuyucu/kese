import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../config/supabase_config.dart';

/// Authenticated user metadata independent of Supabase SDK types.
@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    this.email,
    this.displayName,
    this.avatarUrl,
  });

  final String id;
  final String? email;
  final String? displayName;
  final String? avatarUrl;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AuthUser &&
            other.id == id &&
            other.email == email &&
            other.displayName == displayName &&
            other.avatarUrl == avatarUrl);
  }

  @override
  int get hashCode => Object.hash(id, email, displayName, avatarUrl);
}

/// Abstract authentication contract so tests can swap Supabase with a fake.
abstract class AuthService {
  AuthUser? get currentUser;

  String? get currentAccessToken;

  Stream<AuthUser?> watchAuthUser();

  Future<void> signInWithGoogle();

  Future<void> signOut();
}

/// Real Supabase OAuth implementation using Google Sign-In.
class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this._client);

  final SupabaseClient _client;

  AuthUser? _mapUser(User? user) {
    if (user == null) {
      return null;
    }
    final metadata = user.userMetadata;
    final displayName =
        metadata?['full_name'] as String? ?? metadata?['name'] as String?;
    final avatarUrl = metadata?['avatar_url'] as String?;
    return AuthUser(
      id: user.id,
      email: user.email,
      displayName: displayName,
      avatarUrl: avatarUrl,
    );
  }

  @override
  AuthUser? get currentUser => _mapUser(_client.auth.currentUser);

  @override
  String? get currentAccessToken => _client.auth.currentSession?.accessToken;

  @override
  Stream<AuthUser?> watchAuthUser() {
    return Stream<AuthUser?>.multi((multi) {
      multi.add(currentUser);
      final subscription = _client.auth.onAuthStateChange.listen(
        (event) => multi.add(_mapUser(event.session?.user)),
        onError: multi.addError,
      );
      multi.onCancel = subscription.cancel;
    }, isBroadcast: true);
  }

  @override
  Future<void> signInWithGoogle() async {
    await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb ? null : SupabaseConfig.redirectUri,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }
}
