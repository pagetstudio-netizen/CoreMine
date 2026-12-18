import '../database.dart';

class ServiceTable extends SupabaseTable<ServiceRow> {
  @override
  String get tableName => 'service';

  @override
  ServiceRow createRow(Map<String, dynamic> data) => ServiceRow(data);
}

class ServiceRow extends SupabaseDataRow {
  ServiceRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => ServiceTable();

  int get id => getField<int>('id')!;
  set id(int value) => setField<int>('id', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get whatsapp => getField<String>('whatsapp');
  set whatsapp(String? value) => setField<String>('whatsapp', value);

  String? get whatsappGroup => getField<String>('whatsapp_group');
  set whatsappGroup(String? value) => setField<String>('whatsapp_group', value);

  String? get telegram => getField<String>('telegram');
  set telegram(String? value) => setField<String>('telegram', value);

  String? get telegramGroup => getField<String>('telegram_group');
  set telegramGroup(String? value) => setField<String>('telegram_group', value);
}
