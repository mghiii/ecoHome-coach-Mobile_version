import 'package:supabase_flutter/supabase_flutter.dart';

class EdgeFunctionsService {
  EdgeFunctionsService(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>> invokeJson(
    String functionName, {
    Map<String, dynamic>? body,
  }) async {
    final res = await _client.functions.invoke(
      functionName,
      body: body ?? const <String, dynamic>{},
    );
    final data = res.data;
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return data.map((k, v) => MapEntry(k.toString(), v));
    return {'data': data};
  }
}
