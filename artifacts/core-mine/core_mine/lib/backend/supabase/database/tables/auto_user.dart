import '../database.dart';

class AutoUserTable extends SupabaseTable<AutoUserRow> {
  @override
  String get tableName => 'auto_user';

  @override
  AutoUserRow createRow(Map<String, dynamic> data) => AutoUserRow(data);
}

class AutoUserRow extends SupabaseDataRow {
  AutoUserRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => AutoUserTable();

  int get num => getField<int>('num')!;
  set num(int value) => setField<int>('num', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get id => getField<String>('id');
  set id(String? value) => setField<String>('id', value);

  String? get nom => getField<String>('nom');
  set nom(String? value) => setField<String>('nom', value);

  int? get montant => getField<int>('montant');
  set montant(int? value) => setField<int>('montant', value);

  double? get retour => getField<double>('retour');
  set retour(double? value) => setField<double>('retour', value);

  int? get cycle => getField<int>('cycle');
  set cycle(int? value) => setField<int>('cycle', value);

  DateTime? get expiresAt => getField<DateTime>('expires_at');
  set expiresAt(DateTime? value) => setField<DateTime>('expires_at', value);

  bool? get statutActif => getField<bool>('statut_actif');
  set statutActif(bool? value) => setField<bool>('statut_actif', value);

  bool? get statutExpire => getField<bool>('statut_expire');
  set statutExpire(bool? value) => setField<bool>('statut_expire', value);

  double? get benef => getField<double>('benef');
  set benef(double? value) => setField<double>('benef', value);
}
