import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../data/housing_profile_repository.dart';
import '../services/edge_functions_service.dart';
import '../utils/week_key.dart';

class WeeklyTipsService {
  WeeklyTipsService({
    required SupabaseClient client,
    required SharedPreferences prefs,
  }) : _client = client,
       _prefs = prefs,
       _edge = EdgeFunctionsService(client),
       _housing = HousingProfileRepository(client);

  final SupabaseClient _client;
  final SharedPreferences _prefs;
  final EdgeFunctionsService _edge;
  final HousingProfileRepository _housing;

  String _cacheKey({required String userId, required String week}) =>
      'weeklyTips.$userId.$week.v1';

  Future<Map<String, dynamic>> getWeeklyTips({
    required String userId,
    required String locale,
    bool forceRefresh = false,
  }) async {
    final week = WeekKey.nowKey();
    final key = _cacheKey(userId: userId, week: week);
    if (!forceRefresh) {
      final cached = _prefs.getString(key);
      if (cached != null && cached.isNotEmpty) {
        final decoded = jsonDecode(cached);
        if (decoded is Map<String, dynamic>) return decoded;
        if (decoded is Map) {
          return decoded.map((k, v) => MapEntry(k.toString(), v));
        }
      }
    }

    final housingProfile = await _housing.getForUser(userId);
    final consumptions = await _loadRecentConsumptions(userId);

    final res = await _edge.invokeJson(
      'ai-energy-insights',
      body: {
        'locale': locale,
        'week': week,
        'housingProfile': housingProfile ?? const <String, dynamic>{},
        'recentConsumptions': consumptions,
        'mode': 'weekly_tips',
      },
    );

    await _prefs.setString(key, jsonEncode(res));
    return res;
  }

  Future<List<Map<String, dynamic>>> _loadRecentConsumptions(
    String userId,
  ) async {
    try {
      final orderCandidates = <String>[
        'month',
        'date',
        'period',
        'period_start',
        'billing_month',
        'created_at',
      ];

      PostgrestException? last;
      for (final col in orderCandidates) {
        try {
          final rows = await _client
              .from('consumptions')
              .select('*')
              .or('user_id.eq.$userId,id.eq.$userId')
              .order(col, ascending: false)
              .limit(6);
          return (rows as List).cast<Map<String, dynamic>>();
        } on PostgrestException catch (e) {
          last = e;
          final msg = e.message.toLowerCase();
          final missing =
              (e.code == '42703' || e.code == 'PGRST204') ||
              (msg.contains('could not find') && msg.contains('column'));
          if (missing) continue; // undefined_column / schema cache
        }
      }

      if (last != null) {
        final msg = last.message.toLowerCase();
        final missing =
            (last.code == '42703' || last.code == 'PGRST204') ||
            (msg.contains('could not find') && msg.contains('column'));
        if (!missing) throw last;
      }
      final rows = await _client
          .from('consumptions')
          .select('*')
          .or('user_id.eq.$userId,id.eq.$userId')
          .limit(6);
      return (rows as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return const [];
    }
  }
}
