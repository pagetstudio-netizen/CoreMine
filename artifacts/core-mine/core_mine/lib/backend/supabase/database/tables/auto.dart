import '../database.dart';

class AutoTable extends SupabaseTable<AutoRow> {
  @override
  String get tableName => 'auto';

  @override
  AutoRow createRow(Map<String, dynamic> data) => AutoRow(data);
}

class AutoRow extends SupabaseDataRow {
  AutoRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => AutoTable();

  int get id => getField<int>('id')!;
  set id(int value) => setField<int>('id', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get nom => getField<String>('nom');
  set nom(String? value) => setField<String>('nom', value);

  String? get taux => getField<String>('taux');
  set taux(String? value) => setField<String>('taux', value);

  double? get rendement => getField<double>('rendement');
  set rendement(double? value) => setField<double>('rendement', value);

  int? get jours => getField<int>('jours');
  set jours(int? value) => setField<int>('jours', value);

  bool? get disponibilite => getField<bool>('disponibilite');
  set disponibilite(bool? value) => setField<bool>('disponibilite', value);
}
