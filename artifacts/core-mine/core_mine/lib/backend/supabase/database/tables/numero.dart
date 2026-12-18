import '../database.dart';

class NumeroTable extends SupabaseTable<NumeroRow> {
  @override
  String get tableName => 'numero';

  @override
  NumeroRow createRow(Map<String, dynamic> data) => NumeroRow(data);
}

class NumeroRow extends SupabaseDataRow {
  NumeroRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => NumeroTable();

  int get id => getField<int>('id')!;
  set id(int value) => setField<int>('id', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get methode => getField<String>('methode');
  set methode(String? value) => setField<String>('methode', value);

  String? get numero => getField<String>('numero');
  set numero(String? value) => setField<String>('numero', value);
}
