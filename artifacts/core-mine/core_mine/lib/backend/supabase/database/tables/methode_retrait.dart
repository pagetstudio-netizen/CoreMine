import '../database.dart';

class MethodeRetraitTable extends SupabaseTable<MethodeRetraitRow> {
  @override
  String get tableName => 'methode_retrait';

  @override
  MethodeRetraitRow createRow(Map<String, dynamic> data) =>
      MethodeRetraitRow(data);
}

class MethodeRetraitRow extends SupabaseDataRow {
  MethodeRetraitRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => MethodeRetraitTable();

  int get id => getField<int>('id')!;
  set id(int value) => setField<int>('id', value);

  int? get paysId => getField<int>('pays_id');
  set paysId(int? value) => setField<int>('pays_id', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get logo => getField<String>('logo');
  set logo(String? value) => setField<String>('logo', value);

  String? get reseau => getField<String>('reseau');
  set reseau(String? value) => setField<String>('reseau', value);

  String? get lienPaiement => getField<String>('lien_paiement');
  set lienPaiement(String? value) => setField<String>('lien_paiement', value);

  String? get numeroDepot => getField<String>('numero_depot');
  set numeroDepot(String? value) => setField<String>('numero_depot', value);

  bool? get diponibilite => getField<bool>('diponibilite');
  set diponibilite(bool? value) => setField<bool>('diponibilite', value);
}
