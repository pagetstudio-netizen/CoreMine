import '../database.dart';

class ProduitsTable extends SupabaseTable<ProduitsRow> {
  @override
  String get tableName => 'Produits';

  @override
  ProduitsRow createRow(Map<String, dynamic> data) => ProduitsRow(data);
}

class ProduitsRow extends SupabaseDataRow {
  ProduitsRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => ProduitsTable();

  int get id => getField<int>('id')!;
  set id(int value) => setField<int>('id', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get nomProduits => getField<String>('nom_produits');
  set nomProduits(String? value) => setField<String>('nom_produits', value);

  String? get image => getField<String>('image');
  set image(String? value) => setField<String>('image', value);

  int? get montant => getField<int>('montant');
  set montant(int? value) => setField<int>('montant', value);

  int? get revenus => getField<int>('revenus');
  set revenus(int? value) => setField<int>('revenus', value);

  String? get periode => getField<String>('periode');
  set periode(String? value) => setField<String>('periode', value);

  int? get temps => getField<int>('temps');
  set temps(int? value) => setField<int>('temps', value);

  String? get taux => getField<String>('taux');
  set taux(String? value) => setField<String>('taux', value);

  bool? get disponibilite => getField<bool>('disponibilite');
  set disponibilite(bool? value) => setField<bool>('disponibilite', value);
}
