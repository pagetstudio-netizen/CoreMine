import '/backend/supabase/supabase.dart';
import '/app_state.dart';
import 'country_runtime.dart';

class CountryPaymentDirectory {
  static String callingCodeDigits(String? value) {
    var digits = (value ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    return digits;
  }

  static String displayCallingCode(String? value) {
    final digits = callingCodeDigits(value);
    return digits.isEmpty ? '' : '+$digits';
  }

  static Future<void> ensureDefaultCountrySelected() async {
    final countries = await activeCountries();
    countries.sort(
      (a, b) => (a['nom']?.toString() ?? '')
          .toLowerCase()
          .compareTo((b['nom']?.toString() ?? '').toLowerCase()),
    );

    final currentCode = callingCodeDigits(FFAppState().pays);
    Map<String, dynamic>? selected;
    if (currentCode.isNotEmpty) {
      for (final country in countries) {
        if (callingCodeDigits(country['indicatif']?.toString()) ==
            currentCode) {
          selected = country;
          break;
        }
      }
    }
    if (selected == null) {
      for (final country in countries) {
        if (callingCodeDigits(country['indicatif']?.toString()).isNotEmpty) {
          selected = country;
          break;
        }
      }
    }

    FFAppState().pays = selected?['indicatif']?.toString() ?? '';
    FFAppState().paysNom = selected?['nom']?.toString() ?? '';
  }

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
    final result = await SupaFlow.client.rpc(
      'list_active_countries',
      params: <String, dynamic>{},
    ) as List;
    return result.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }
}
