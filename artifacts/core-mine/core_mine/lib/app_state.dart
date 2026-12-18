import 'package:flutter/material.dart';
import 'backend/supabase/supabase.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'flutter_flow/flutter_flow_util.dart';

class FFAppState extends ChangeNotifier {
  static FFAppState _instance = FFAppState._internal();

  factory FFAppState() {
    return _instance;
  }

  FFAppState._internal();

  static void reset() {
    _instance = FFAppState._internal();
  }

  Future initializePersistedState() async {}

  void update(VoidCallback callback) {
    callback();
    notifyListeners();
  }

  String _pays = '+000';
  String get pays => _pays;
  set pays(String value) {
    _pays = value;
  }

  bool _toggle = false;
  bool get toggle => _toggle;
  set toggle(bool value) {
    _toggle = value;
  }

  bool _solde = true;
  bool get solde => _solde;
  set solde(bool value) {
    _solde = value;
  }

  String _logoRetrait =
      'https://ixfrmsbzuvilntgiokdz.supabase.co/storage/v1/object/public/images/images/Orange_money-removebg-preview1.png';
  String get logoRetrait => _logoRetrait;
  set logoRetrait(String value) {
    _logoRetrait = value;
  }

  String _reseau = 'Orange Money (OM)';
  String get reseau => _reseau;
  set reseau(String value) {
    _reseau = value;
  }

  bool _cm1 = false;
  bool get cm1 => _cm1;
  set cm1(bool value) {
    _cm1 = value;
  }

  bool _cm2 = false;
  bool get cm2 => _cm2;
  set cm2(bool value) {
    _cm2 = value;
  }

  bool _cm3 = false;
  bool get cm3 => _cm3;
  set cm3(bool value) {
    _cm3 = value;
  }

  bool _cm4 = false;
  bool get cm4 => _cm4;
  set cm4(bool value) {
    _cm4 = value;
  }

  bool _cm5 = false;
  bool get cm5 => _cm5;
  set cm5(bool value) {
    _cm5 = value;
  }

  bool _produitcm = false;
  bool get produitcm => _produitcm;
  set produitcm(bool value) {
    _produitcm = value;
  }

  bool _promu = false;
  bool get promu => _promu;
  set promu(bool value) {
    _promu = value;
  }

  int _revenu = 0;
  int get revenu => _revenu;
  set revenu(int value) {
    _revenu = value;
  }

  bool _retraitBonus = false;
  bool get retraitBonus => _retraitBonus;
  set retraitBonus(bool value) {
    _retraitBonus = value;
  }
}
