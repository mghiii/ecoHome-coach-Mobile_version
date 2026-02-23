import 'package:supabase_flutter/supabase_flutter.dart';

class UserRoleRepository {
  UserRoleRepository(this._client);

  final SupabaseClient _client;

  Future<bool> isAdmin(String userId) async {
    try {
      final row = await _client
          .from('user_roles')
          .select('role')
          .eq('user_id', userId)
          .maybeSingle();
      final role = row?['role']?.toString().toLowerCase();
      return role == 'admin';
    } on PostgrestException {
      // Some schemas store roles directly on profiles.
      final row = await _client
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .maybeSingle();
      final role = row?['role']?.toString().toLowerCase();
      return role == 'admin';
    }
  }
}
