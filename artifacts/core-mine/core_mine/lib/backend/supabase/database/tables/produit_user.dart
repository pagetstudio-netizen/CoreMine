import '../database.dart';

class ProduitUserTable extends SupabaseTable<ProduitUserRow> {
  @override
  String get tableName => 'produit_user';

  @override
  ProduitUserRow createRow(Map<String, dynamic> data) => ProduitUserRow(data);
}

class ProduitUserRow extends SupabaseDataRow {
  ProduitUserRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => ProduitUserTable();

  int get num => getField<int>('num')!;
  set num(int value) => setField<int>('num', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get nom => getField<String>('nom');
  set nom(String? value) => setField<String>('nom', value);

  String? get image => getField<String>('image');
  set image(String? value) => setField<String>('image', value);

  int? get montant => getField<int>('montant');
  set montant(int? value) => setField<int>('montant', value);

  double? get revenu => getField<double>('revenu');
  set revenu(double? value) => setField<double>('revenu', value);

  String? get periode => getField<String>('periode');
  set periode(String? value) => setField<String>('periode', value);

  int? get temps => getField<int>('temps');
  set temps(int? value) => setField<int>('temps', value);

  String? get taux => getField<String>('taux');
  set taux(String? value) => setField<String>('taux', value);

  bool? get collecte => getField<bool>('collecte');
  set collecte(bool? value) => setField<bool>('collecte', value);

  String? get id => getField<String>('id');
  set id(String? value) => setField<String>('id', value);

  DateTime? get expiresAt => getField<DateTime>('expires_at');
  set expiresAt(DateTime? value) => setField<DateTime>('expires_at', value);
}
