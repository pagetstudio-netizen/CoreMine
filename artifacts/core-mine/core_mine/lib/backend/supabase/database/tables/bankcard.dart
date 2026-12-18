import '../database.dart';

class BankcardTable extends SupabaseTable<BankcardRow> {
  @override
  String get tableName => 'bankcard';

  @override
  BankcardRow createRow(Map<String, dynamic> data) => BankcardRow(data);
}

class BankcardRow extends SupabaseDataRow {
  BankcardRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => BankcardTable();

  String get id => getField<String>('id')!;
  set id(String value) => setField<String>('id', value);

  String get numero => getField<String>('numero')!;
  set numero(String value) => setField<String>('numero', value);

  String get nomClient => getField<String>('nom_client')!;
  set nomClient(String value) => setField<String>('nom_client', value);

  String get methode => getField<String>('methode')!;
  set methode(String value) => setField<String>('methode', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);
}
