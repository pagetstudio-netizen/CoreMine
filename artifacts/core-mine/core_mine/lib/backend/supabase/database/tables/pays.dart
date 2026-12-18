import '../database.dart';

class PaysTable extends SupabaseTable<PaysRow> {
  @override
  String get tableName => 'pays';

  @override
  PaysRow createRow(Map<String, dynamic> data) => PaysRow(data);
}

class PaysRow extends SupabaseDataRow {
  PaysRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => PaysTable();

  int get id => getField<int>('id')!;
  set id(int value) => setField<int>('id', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get nom => getField<String>('nom');
  set nom(String? value) => setField<String>('nom', value);

  String? get indicatif => getField<String>('indicatif');
  set indicatif(String? value) => setField<String>('indicatif', value);
}
