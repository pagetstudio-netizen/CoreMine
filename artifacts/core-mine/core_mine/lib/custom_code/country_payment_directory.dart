import '/backend/supabase/supabase.dart';
import 'country_runtime.dart';

class CountryPaymentDirectory {
  static Future<void> refreshCurrentUserCountry() async {
    final result = await SupaFlow.client.rpc('current_user_country_settings');
    if (result is Map) {
      CountryRuntime.currencySymbol =
          result['currency_symbol']?.toString() ?? '';
    } else {
      CountryRuntime.currencySymbol = '';
    }
  }

  static Future<List<Map<String, dynamic>>> currentUserOperators() async {
    final result =
        await SupaFlow.client.rpc('list_current_user_operators') as List;
    return result.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  static Future<List<Map<String, dynamic>>> activeCountries() async {
    final result = await SupaFlow.client.rpc('list_active_countries') as List;
    return result.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }
}
