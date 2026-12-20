/// Validates a local phone number against the provider's per-country format.
/// Returns `null` when valid, or a localized error message when invalid.
String? validateLocalPhoneForCountry(
  String callingCodeOrIso,
  String rawPhone, {
  required bool isFrench,
}) {
  final digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
  final normalized = callingCodeOrIso.trim().toUpperCase().replaceAll('+', '');

  if (normalized == '228' || normalized == 'TG') {
    if (!RegExp(r'^\d{8}$').hasMatch(digits)) {
      return isFrench
          ? 'Format Togo invalide : saisissez exactement 8 chiffres (sans indicatif).'
          : 'Invalid Togo format: enter exactly 8 digits (without country code).';
    }
    return null;
  }

  if (normalized == '229' || normalized == 'BJ') {
    if (!RegExp(r'^01\d{8}$').hasMatch(digits)) {
      return isFrench
          ? 'Format Bénin invalide : saisissez 10 chiffres commençant par 01.'
          : 'Invalid Benin format: enter 10 digits starting with 01.';
    }
    return null;
  }

  if (normalized == '225' || normalized == 'CI') {
    if (!RegExp(r'^0\d{9}$').hasMatch(digits)) {
      return isFrench
          ? 'Format Côte d’Ivoire invalide : saisissez 10 chiffres commençant par 0.'
          : 'Invalid Ivory Coast format: enter 10 digits starting with 0.';
    }
    return null;
  }

  if (normalized == '237' || normalized == 'CM') {
    if (!RegExp(r'^(?:[1-9]\d{8}|0\d{9})$').hasMatch(digits)) {
      return isFrench
          ? 'Format Cameroun invalide : saisissez 9 chiffres (ou 10 chiffres commençant par 0).'
          : 'Invalid Cameroon format: enter 9 digits (or 10 digits starting with 0).';
    }
    return null;
  }

  if (digits.length < 6 || digits.length > 15) {
    return isFrench
        ? 'Entrez un numéro de téléphone valide.'
        : 'Enter a valid phone number.';
  }
  return null;
}
