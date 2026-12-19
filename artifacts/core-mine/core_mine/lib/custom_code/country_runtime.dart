class CountryRuntime {
  static String currencySymbol = '';

  static String replaceCurrency(String text) {
    final symbol = currencySymbol.trim();
    if (symbol.isEmpty) return text;
    return text.replaceAll('FCFA', symbol);
  }
}
