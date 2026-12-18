import '../database.dart';

class BonusJourTable extends SupabaseTable<BonusJourRow> {
  @override
  String get tableName => 'bonus_jour';

  @override
  BonusJourRow createRow(Map<String, dynamic> data) => BonusJourRow(data);
}

class BonusJourRow extends SupabaseDataRow {
  BonusJourRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => BonusJourTable();

  int get id => getField<int>('id')!;
  set id(int value) => setField<int>('id', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  int? get jours => getField<int>('jours');
  set jours(int? value) => setField<int>('jours', value);
}
