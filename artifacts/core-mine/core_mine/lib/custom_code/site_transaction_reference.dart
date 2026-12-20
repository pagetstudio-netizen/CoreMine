String siteTransactionReference(String prefix, int number) {
  final paddedNumber = number.toString().padLeft(6, "0");
  return "$prefix-$paddedNumber";
}
