import '../database.dart';

class RetraitTable extends SupabaseTable<RetraitRow> {
  @override
  String get tableName => 'retrait';

  @override
  RetraitRow createRow(Map<String, dynamic> data) => RetraitRow(data);
}

class RetraitRow extends SupabaseDataRow {
  RetraitRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => RetraitTable();

  int get num => getField<int>('num')!;
  set num(int value) => setField<int>('num', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get id => getField<String>('id');
  set id(String? value) => setField<String>('id', value);

  int? get montant => getField<int>('montant');
  set montant(int? value) => setField<int>('montant', value);

  String? get methode => getField<String>('methode');
  set methode(String? value) => setField<String>('methode', value);

  String? get adresse => getField<String>('adresse');
  set adresse(String? value) => setField<String>('adresse', value);

  String? get type => getField<String>('type');
  set type(String? value) => setField<String>('type', value);

  bool? get traitement => getField<bool>('traitement');
  set traitement(bool? value) => setField<bool>('traitement', value);

  bool? get termine => getField<bool>('termine');
  set termine(bool? value) => setField<bool>('termine', value);

  bool? get rejete => getField<bool>('rejete');
  set rejete(bool? value) => setField<bool>('rejete', value);

  int? get requestVersion => getField<int>('request_version');
  set requestVersion(int? value) => setField<int>('request_version', value);

  int? get frais => getField<int>('frais');
  set frais(int? value) => setField<int>('frais', value);

  int? get montantNet => getField<int>('montant_net');
  set montantNet(int? value) => setField<int>('montant_net', value);

  bool? get soldeReserve => getField<bool>('solde_reserve');
  set soldeReserve(bool? value) => setField<bool>('solde_reserve', value);

  String? get ppayCountryIso => getField<String>('ppay_country_iso');
  String? get ppayMerchantOrderNo => getField<String>('ppay_merchant_order_no');
  String? get ppayProviderOrderId => getField<String>('ppay_provider_order_id');
  int? get ppayState => getField<int>('ppay_state');
  String? get ppayChannelOrderNo => getField<String>('ppay_channel_order_no');
  String? get ppayVoucher => getField<String>('ppay_voucher');
  String? get ppayErrorMessage => getField<String>('ppay_error_message');
  DateTime? get ppaySubmittedAt => getField<DateTime>('ppay_submitted_at');
  DateTime? get ppayCheckedAt => getField<DateTime>('ppay_checked_at');
}
