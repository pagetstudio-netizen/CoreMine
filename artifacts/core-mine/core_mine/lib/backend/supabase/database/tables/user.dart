import '../database.dart';

class UserTable extends SupabaseTable<UserRow> {
  @override
  String get tableName => 'user';

  @override
  UserRow createRow(Map<String, dynamic> data) => UserRow(data);
}

class UserRow extends SupabaseDataRow {
  UserRow(Map<String, dynamic> data) : super(data);

  @override
  SupabaseTable get table => UserTable();

  int get num => getField<int>('num')!;
  set num(int value) => setField<int>('num', value);

  DateTime? get createdAt => getField<DateTime>('created_at');
  set createdAt(DateTime? value) => setField<DateTime>('created_at', value);

  String? get id => getField<String>('id');
  set id(String? value) => setField<String>('id', value);

  String? get email => getField<String>('email');
  set email(String? value) => setField<String>('email', value);

  String? get codeInvitation => getField<String>('code_invitation');
  set codeInvitation(String? value) =>
      setField<String>('code_invitation', value);

  String? get codeParrain => getField<String>('code_parrain');
  set codeParrain(String? value) => setField<String>('code_parrain', value);

  double? get solde => getField<double>('solde');
  set solde(double? value) => setField<double>('solde', value);

  String? get pays => getField<String>('pays');
  set pays(String? value) => setField<String>('pays', value);

  String? get whatsapp => getField<String>('whatsapp');
  set whatsapp(String? value) => setField<String>('whatsapp', value);

  int? get ttRecharge => getField<int>('tt_recharge');
  set ttRecharge(int? value) => setField<int>('tt_recharge', value);

  int? get ttRetrait => getField<int>('tt_retrait');
  set ttRetrait(int? value) => setField<int>('tt_retrait', value);

  double? get ttRevenu => getField<double>('tt_revenu');
  set ttRevenu(double? value) => setField<double>('tt_revenu', value);

  int? get ttMachine => getField<int>('tt_machine');
  set ttMachine(int? value) => setField<int>('tt_machine', value);

  int? get niveauCm => getField<int>('niveau_cm');
  set niveauCm(int? value) => setField<int>('niveau_cm', value);

  double? get revenuAuj => getField<double>('revenu_auj');
  set revenuAuj(double? value) => setField<double>('revenu_auj', value);

  double? get revenuHash => getField<double>('revenu_hash');
  set revenuHash(double? value) => setField<double>('revenu_hash', value);

  int? get valeurProduits => getField<int>('valeur_produits');
  set valeurProduits(int? value) => setField<int>('valeur_produits', value);

  double? get revenuMinage => getField<double>('revenu_minage');
  set revenuMinage(double? value) => setField<double>('revenu_minage', value);

  double? get valeurMinage => getField<double>('valeur_minage');
  set valeurMinage(double? value) => setField<double>('valeur_minage', value);

  double? get ttRevenucumule => getField<double>('tt_revenucumule');
  set ttRevenucumule(double? value) =>
      setField<double>('tt_revenucumule', value);

  String? get parrainId => getField<String>('parrain_id');
  set parrainId(String? value) => setField<String>('parrain_id', value);

  int? get uvLv1 => getField<int>('uv_lv1');
  set uvLv1(int? value) => setField<int>('uv_lv1', value);

  int? get uvLv2 => getField<int>('uv_lv2');
  set uvLv2(int? value) => setField<int>('uv_lv2', value);

  int? get uvLv3 => getField<int>('uv_lv3');
  set uvLv3(int? value) => setField<int>('uv_lv3', value);

  int? get ttParrainage => getField<int>('tt_parrainage');
  set ttParrainage(int? value) => setField<int>('tt_parrainage', value);

  String? get telephone => getField<String>('telephone');
  set telephone(String? value) => setField<String>('telephone', value);

  double? get soldeBonus => getField<double>('solde_bonus');
  set soldeBonus(double? value) => setField<double>('solde_bonus', value);

  int? get pointLotterie => getField<int>('point_lotterie');
  set pointLotterie(int? value) => setField<int>('point_lotterie', value);

  bool? get bonusRecu => getField<bool>('bonus_reçu');
  set bonusRecu(bool? value) => setField<bool>('bonus_reçu', value);

  DateTime? get bonusClaimedOn => getField<DateTime>('bonus_claimed_on');
  set bonusClaimedOn(DateTime? value) =>
      setField<DateTime>('bonus_claimed_on', value);

  int? get bonusStreakDay => getField<int>('bonus_streak_day');
  set bonusStreakDay(int? value) => setField<int>('bonus_streak_day', value);

  double? get benefLv1 => getField<double>('benef_lv1');
  set benefLv1(double? value) => setField<double>('benef_lv1', value);

  double? get benefLv2 => getField<double>('benef_lv2');
  set benefLv2(double? value) => setField<double>('benef_lv2', value);

  double? get tTBenefice => getField<double>('TT_benefice');
  set tTBenefice(double? value) => setField<double>('TT_benefice', value);

  double? get benefLv3 => getField<double>('benef_lv3');
  set benefLv3(double? value) => setField<double>('benef_lv3', value);
}
