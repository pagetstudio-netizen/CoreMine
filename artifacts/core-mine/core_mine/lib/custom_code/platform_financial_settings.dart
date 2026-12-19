import '/backend/supabase/supabase.dart';

class PlatformFinancialSettings {
  static Map<String, dynamic>? _cached;
  static DateTime? _cachedAt;

  static Future<Map<String, dynamic>> load({bool forceRefresh = false}) async {
    final cacheAge = _cachedAt == null
        ? null
        : DateTime.now().difference(_cachedAt!);
    if (!forceRefresh &&
        _cached != null &&
        cacheAge != null &&
        cacheAge < const Duration(seconds: 20)) {
      return Map<String, dynamic>.from(_cached!);
    }

    final result = await SupaFlow.client.rpc(
      'platform_financial_settings',
      params: <String, dynamic>{},
    );
    final settings = Map<String, dynamic>.from(result as Map);
    _cached = settings;
    _cachedAt = DateTime.now();
    return Map<String, dynamic>.from(settings);
  }

  static void invalidate() {
    _cached = null;
    _cachedAt = null;
  }

  static int integer(Map<String, dynamic> settings, String key) =>
      int.tryParse(settings[key]?.toString() ?? '') ?? 0;
}
