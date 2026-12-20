import 'package:uuid/uuid.dart';
import '/custom_code/platform_financial_settings.dart';

String normalizeDepositNumber(String value) =>
    value.trim().replaceAll(RegExp(r'[\s().-]'), '');

bool isValidDepositNumber(String value) =>
    RegExp(r'^\+?[0-9]{6,15}$').hasMatch(normalizeDepositNumber(value));

/// Keeps a request identity across retries, including uncertain network errors.
class MobileDepositRequest {
  String? _requestId;
  String? _fingerprint;
  bool _sending = false;
  int? lastTransactionNumber;

  void clearRequest() {
    _requestId = null;
    _fingerprint = null;
  }

  Future<bool> submit({
    required int? amount,
    required String number,
    required String network,
    String? countryIso,
    required Future<dynamic> Function(Map<String, dynamic>) send,
  }) async {
    if (_sending) return false;
    lastTransactionNumber = null;
    final settings = await PlatformFinancialSettings.load();
    final minimum =
        PlatformFinancialSettings.integer(settings, 'min_deposit_amount');
    if (amount == null || amount < minimum) {
      throw FormatException('Le montant minimum de dépôt est de $minimum FCFA.');
    }
    final isPPay = network.trim() == 'PPay';
    if (!isPPay && !isValidDepositNumber(number)) {
      throw const FormatException('Saisis un numéro de dépôt valide.');
    }
    if (isPPay &&
        !const {'TG', 'BJ', 'CI', 'CM'}.contains(countryIso?.toUpperCase())) {
      throw const FormatException('Sélectionne un pays PPay disponible.');
    }
    if (network.trim().isEmpty || network.length > 80) {
      throw const FormatException('Réseau de dépôt invalide.');
    }
    final account = isPPay ? '' : normalizeDepositNumber(number);
    final country = isPPay ? countryIso!.toUpperCase() : '';
    final fingerprint = '$amount|$account|$network|$country';
    if (_fingerprint != fingerprint) {
      _fingerprint = fingerprint;
      _requestId = const Uuid().v4();
    }
    _sending = true;
    try {
      final result = await send({
        'p_request_id': _requestId,
        'p_amount': amount,
        'p_reseau': network,
        'p_numero_compte': isPPay ? null : account,
        if (isPPay) 'p_country_iso': country,
      });
      if (result is! num) {
        throw StateError('La demande de recharge n’a pas été confirmée.');
      }
      lastTransactionNumber = result.toInt();
      return true;
    } finally {
      _sending = false;
    }
  }
}
