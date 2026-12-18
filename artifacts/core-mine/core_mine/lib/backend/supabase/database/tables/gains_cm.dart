import '../database.dart';

class GainsCmTable extends SupabaseTable<GainsCmRow> {
  @override
  String get tableName => 'gains_cm';

  @override
  GainsCmRow createRow(Map<String, dynamic> data) => GainsCmRow(data);
}

class GainsCmRow extends SupabaseDataRow {
  GainsCmRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => GainsCmTable();

  int get num => getField<int>('num')!;
  set num(int value) => setField<int>('num', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get id => getField<String>('id');
  set id(String? value) => setField<String>('id', value);

  int? get nivCmD => getField<int>('niv_cmD');
  set nivCmD(int? value) => setField<int>('niv_cmD', value);

  int? get nivCmF => getField<int>('niv_cmF');
  set nivCmF(int? value) => setField<int>('niv_cmF', value);

  int? get qtsD => getField<int>('qts_D');
  set qtsD(int? value) => setField<int>('qts_D', value);

  int? get qtsF => getField<int>('qts_F');
  set qtsF(int? value) => setField<int>('qts_F', value);

  String? get info => getField<String>('Info');
  set info(String? value) => setField<String>('Info', value);

  bool? get collecte => getField<bool>('collecte');
  set collecte(bool? value) => setField<bool>('collecte', value);

  double? get taux => getField<double>('taux');
  set taux(double? value) => setField<double>('taux', value);

  bool? get visibilite => getField<bool>('visibilite');
  set visibilite(bool? value) => setField<bool>('visibilite', value);
}
