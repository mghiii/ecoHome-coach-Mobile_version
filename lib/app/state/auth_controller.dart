import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

class AuthController extends ChangeNotifier {
  AuthController(this._client) {
    _session = _client.auth.currentSession;
    _sub = _client.auth.onAuthStateChange.listen((data) {
      _session = data.session;
      notifyListeners();
    });
  }

  final SupabaseClient _client;
  late final StreamSubscription<AuthState> _sub;
  Session? _session;

  Session? get session => _session;
  User? get user => _session?.user;
  bool get isSignedIn => user != null;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}

final authControllerProvider = ChangeNotifierProvider<AuthController>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final controller = AuthController(client);
  ref.onDispose(controller.dispose);
  return controller;
});
