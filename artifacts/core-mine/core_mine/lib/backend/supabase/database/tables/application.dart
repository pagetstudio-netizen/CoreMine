import '../database.dart';

class ApplicationTable extends SupabaseTable<ApplicationRow> {
  @override
  String get tableName => 'application';

  @override
  ApplicationRow createRow(Map<String, dynamic> data) => ApplicationRow(data);
}

class ApplicationRow extends SupabaseDataRow {
  ApplicationRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => ApplicationTable();

  int get id => getField<int>('id')!;
  set id(int value) => setField<int>('id', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get lien => getField<String>('lien');
  set lien(String? value) => setField<String>('lien', value);
}
