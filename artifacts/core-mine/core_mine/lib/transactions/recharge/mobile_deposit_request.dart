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

  void clearRequest() {
    _requestId = null;
    _fingerprint = null;
  }

  Future<bool> submit({
    required int? amount,
    required String number,
    required String network,
    required Future<dynamic> Function(Map<String, dynamic>) send,
  }) async {
    if (_sending) return false;
    final settings = await PlatformFinancialSettings.load();
    final minimum =
        PlatformFinancialSettings.integer(settings, 'min_deposit_amount');
    if (amount == null || amount < minimum) {
      throw FormatException('Le montant minimum de dépôt est de $minimum FCFA.');
    }
    if (!isValidDepositNumber(number)) {
      throw const FormatException('Saisis un numéro de dépôt valide.');
    }
    if (network.trim().isEmpty || network.length > 80) {
      throw const FormatException('Réseau de dépôt invalide.');
    }
    final account = normalizeDepositNumber(number);
    final fingerprint = '$amount|$account|$network';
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
        'p_numero_compte': account,
      });
      if (result is! num) {
        throw StateError('La demande de recharge n’a pas été confirmée.');
      }
      return true;
    } finally {
      _sending = false;
    }
  }
}
