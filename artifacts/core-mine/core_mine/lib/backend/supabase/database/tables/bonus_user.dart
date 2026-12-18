import '../database.dart';

class BonusUserTable extends SupabaseTable<BonusUserRow> {
  @override
  String get tableName => 'bonus_user';

  @override
  BonusUserRow createRow(Map<String, dynamic> data) => BonusUserRow(data);
}

class BonusUserRow extends SupabaseDataRow {
  BonusUserRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => BonusUserTable();

  int get num => getField<int>('num')!;
  set num(int value) => setField<int>('num', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get id => getField<String>('id');
  set id(String? value) => setField<String>('id', value);

  String? get typeBonus => getField<String>('type_bonus');
  set typeBonus(String? value) => setField<String>('type_bonus', value);

  int? get montant => getField<int>('montant');
  set montant(int? value) => setField<int>('montant', value);
}
