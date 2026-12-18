import '../database.dart';

class RechargeTable extends SupabaseTable<RechargeRow> {
  @override
  String get tableName => 'recharge';

  @override
  RechargeRow createRow(Map<String, dynamic> data) => RechargeRow(data);
}

class RechargeRow extends SupabaseDataRow {
  RechargeRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => RechargeTable();

  int get num => getField<int>('num')!;
  set num(int value) => setField<int>('num', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get id => getField<String>('id');
  set id(String? value) => setField<String>('id', value);

  String? get type => getField<String>('type');
  set type(String? value) => setField<String>('type', value);

  int? get montant => getField<int>('montant');
  set montant(int? value) => setField<int>('montant', value);

  String? get numeroCompte => getField<String>('numero_compte');
  set numeroCompte(String? value) => setField<String>('numero_compte', value);

  String? get reseau => getField<String>('reseau');
  set reseau(String? value) => setField<String>('reseau', value);

  bool? get traitement => getField<bool>('traitement');
  set traitement(bool? value) => setField<bool>('traitement', value);

  bool? get termine => getField<bool>('termine');
  set termine(bool? value) => setField<bool>('termine', value);

  bool? get rejete => getField<bool>('rejete');
  set rejete(bool? value) => setField<bool>('rejete', value);

  int? get requestVersion => getField<int>('request_version');
  set requestVersion(int? value) => setField<int>('request_version', value);
}
