import 'package:supabase_flutter/supabase_flutter.dart';

class HousingProfileRepository {
  HousingProfileRepository(this._client);

  final SupabaseClient _client;

  Future<bool> existsForUser(String userId) async {
    // Try common schemas:
    // - housing_profiles.user_id = auth.uid()
    // - housing_profiles.id = auth.uid() (1:1)
    try {
      final row = await _client
          .from('housing_profiles')
          .select('id')
          .eq('user_id', userId)
          .maybeSingle();
      return row != null;
    } on PostgrestException {
      final row = await _client
          .from('housing_profiles')
          .select('id')
          .eq('id', userId)
          .maybeSingle();
      return row != null;
    }
  }

  Future<Map<String, dynamic>?> getForUser(String userId) async {
    try {
      return await _client
          .from('housing_profiles')
          .select('*')
          .eq('user_id', userId)
          .maybeSingle();
    } on PostgrestException {
      return await _client
          .from('housing_profiles')
          .select('*')
          .eq('id', userId)
          .maybeSingle();
    }
  }

  Future<void> upsertForUser({
    required String userId,
    required Map<String, dynamic> data,
  }) async {
    // Best effort: try user_id schema first, fall back to id schema.
    try {
      await _client.from('housing_profiles').upsert({
        'user_id': userId,
        ...data,
      });
    } on PostgrestException {
      await _client.from('housing_profiles').upsert({'id': userId, ...data});
    }
  }
}
