import '/flutter_flow/flutter_flow_icon_button.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/flutter_flow_util.dart';
import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart' hide Container, Image;
import '/flutter_flow/html_asset_image.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '/backend/supabase/supabase.dart';
import '/custom_code/country_payment_directory.dart';
import '/custom_code/payment_navigation.dart';
import '/notifications/pays/pays_widget.dart';
import '/custom_code/site_transaction_reference.dart';
import 'recharge_model.dart';
import 'mobile_deposit_request.dart';
import '/custom_code/platform_financial_settings.dart';
export 'recharge_model.dart';

class RechargeWidget extends StatefulWidget {
  const RechargeWidget({super.key});

  static String routeName = 'recharge';
  static String routePath = '/recharge';

  @override
  State<RechargeWidget> createState() => _RechargeWidgetState();
}

class _RechargeWidgetState extends State<RechargeWidget> {
  late RechargeModel _model;

  final scaffoldKey = GlobalKey<ScaffoldState>();
  final _depositRequest = MobileDepositRequest();
  bool _submittingDeposit = false;
  int? _minimumDepositAmount;
  Map<String, dynamic>? _registeredCountry;
  Map<String, dynamic>? _latestPPayDeposit;
  Timer? _depositStatusTimer;
  bool _depositAmountEdited = false;

  List<int> get _quickDepositAmounts {
    final minimum = _minimumDepositAmount ?? 3000;
    return [minimum, minimum * 2, minimum * 5, minimum * 10];
  }

  @override
  void initState() {
    super.initState();
    _model = createModel(context, () => RechargeModel());

    _model.textController ??= TextEditingController();
    _model.textFieldFocusNode ??= FocusNode();
    _model.textController?.text = '3000';
    _loadMinimumDeposit();
    _loadRegistrationCountry();
    _depositStatusTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _loadLatestPPayDeposit(),
    );
  }

  Future<int?> _loadMinimumDeposit() async {
    try {
      final settings = await PlatformFinancialSettings.load();
      final minimum =
          PlatformFinancialSettings.integer(settings, 'min_deposit_amount');
      if (mounted) {
        setState(() {
          _minimumDepositAmount = minimum;
          if (!_depositAmountEdited) {
            _model.textController?.text = minimum.toString();
          }
        });
      }
      return minimum;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadRegistrationCountry() async {
    try {
      final result =
          await SupaFlow.client.rpc('current_user_country_settings');
      if (result is! Map) return;
      final country = Map<String, dynamic>.from(result);
      _registeredCountry = country;
      FFAppState().pays = country['indicatif']?.toString() ?? '';
      FFAppState().paysNom = country['nom']?.toString() ?? '';
      if (mounted) setState(() {});
      await _loadLatestPPayDeposit();
    } catch (_) {
      if (mounted) {
        _showDepositMessage('Impossible de charger le pays de votre inscription.');
      }
    }
  }

  Future<void> _loadLatestPPayDeposit({int? transactionNumber}) async {
    try {
      final result = transactionNumber == null
          ? await SupaFlow.client.rpc('my_ppay_deposit_status')
          : await SupaFlow.client.rpc(
              'my_ppay_deposit_status',
              params: {'p_num': transactionNumber},
            );
      if (!mounted) return;
      setState(() {
        _latestPPayDeposit =
            result is Map ? Map<String, dynamic>.from(result) : null;
      });
    } catch (_) {
      // The request itself remains available if status polling is temporarily down.
    }
  }

  String _registeredCountryIso() =>
      _registeredCountry?['code_iso']?.toString().toUpperCase() ?? '';

  String _selectedCountryLabel() {
    final name = _registeredCountry?['nom']?.toString() ?? '';
    final symbol = _registeredCountry?['currency_symbol']?.toString() ?? '';
    if (name.isEmpty) return 'Chargement du pays…';
    return symbol.isEmpty ? name : '$name · $symbol';
  }

  Future<void> _openCountryPicker() async {
    if (_registeredCountry == null) {
      await _loadRegistrationCountry();
      if (_registeredCountry == null || !mounted) return;
    }
    final registeredCode = CountryPaymentDirectory.callingCodeDigits(
      _registeredCountry?['indicatif']?.toString(),
    );
    FFAppState().pays = _registeredCountry?['indicatif']?.toString() ?? '';
    FFAppState().paysNom = _registeredCountry?['nom']?.toString() ?? '';
    await showModalBottomSheet<void>(
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      enableDrag: false,
      context: context,
      builder: (modalContext) => Padding(
        padding: MediaQuery.viewInsetsOf(modalContext),
        child: const SizedBox(height: 400, child: PaysWidget()),
      ),
    );
    if (!mounted) return;
    final selectedCode =
        CountryPaymentDirectory.callingCodeDigits(FFAppState().pays);
    if (selectedCode != registeredCode) {
      FFAppState().pays = _registeredCountry?['indicatif']?.toString() ?? '';
      FFAppState().paysNom = _registeredCountry?['nom']?.toString() ?? '';
      _showDepositMessage(
        'Utilisez le pays sélectionné lors de votre inscription.',
      );
    }
    setState(() {});
  }

  @override
  void dispose() {
    _depositStatusTimer?.cancel();
    _model.dispose();

    super.dispose();
  }

  Future<void> _submitPpayDeposit() async {
    final amount = int.tryParse(_model.textController?.text.trim() ?? '');
    if (amount == null) {
      _showDepositMessage('Saisissez un montant valide.');
      return;
    }
    final countryIso = _registeredCountryIso();
    if (countryIso.isEmpty) {
      _showDepositMessage('Impossible de déterminer le pays de votre inscription.');
      return;
    }

    // Reserve a browser tab while the click still has user activation.
    final paymentNavigation = reservePaymentNavigation();
    setState(() => _submittingDeposit = true);
    try {
      final minimum = await _loadMinimumDeposit();
      if (minimum == null) {
        paymentNavigation?.close();
        _showDepositMessage('Impossible de charger le minimum de dépôt.');
        return;
      }
      if (amount < minimum) {
        paymentNavigation?.close();
        _showDepositMessage('Le montant minimum de dépôt est de $minimum FCFA.');
        return;
      }

      final saved = await _depositRequest.submit(
        amount: amount,
        number: '',
        network: 'PPay',
        countryIso: countryIso,
        send: (params) => SupaFlow.client.rpc(
          'request_recharge',
          params: params,
        ),
      );
      if (!saved) {
        paymentNavigation?.close();
        return;
      }
      final transactionNumber = _depositRequest.lastTransactionNumber;
      if (transactionNumber == null) {
        paymentNavigation?.close();
        _showDepositMessage('La référence du dépôt est indisponible.');
        return;
      }
      _depositRequest.clearRequest();
      await _loadLatestPPayDeposit(transactionNumber: transactionNumber);
      final paymentLink = _validPaymentLink(
        _latestPPayDeposit?['ppay_pay_data']?.toString() ?? '',
      );
      if (paymentLink == null) {
        paymentNavigation?.close();
        _showDepositMessage(
          'Demande créée. Le lien de paiement n’est pas disponible pour le moment.',
        );
        return;
      }

      if (paymentNavigation != null) {
        if (!paymentNavigation.open(paymentLink)) {
          paymentNavigation.close();
          _showDepositMessage('Impossible d’ouvrir la page de paiement.');
          return;
        }
      } else if (!await _openPaymentLink(paymentLink)) {
        return;
      }

      if (mounted) {
        _showDepositMessage('Demande créée. La page de paiement s’ouvre.');
      }
    } catch (error) {
      paymentNavigation?.close();
      final errorText = error.toString();
      final currentMinimum = errorText.contains('minimum_recharge_not_met')
          ? await _loadMinimumDeposit()
          : null;
      final message = errorText.contains('deposit_country_must_match_registration')
          ? 'Utilisez le pays sélectionné lors de votre inscription.'
          : errorText.contains('ppay_customer_phone_invalid_')
              ? 'Le numéro de votre inscription ne respecte pas le format requis pour ce pays.'
              : errorText.contains('ppay_provider') ||
                      errorText.contains('ppay_credentials_missing')
                  ? 'Impossible de démarrer le paiement. Réessaie plus tard.'
          : currentMinimum != null
              ? 'Le montant minimum de dépôt est de $currentMinimum FCFA.'
              : 'Impossible d’envoyer la demande de dépôt. Réessaie.';
      _showDepositMessage(message);
    } finally {
      if (mounted) setState(() => _submittingDeposit = false);
    }
  }

  String? _validPaymentLink(String link) {
    final uri = Uri.tryParse(link);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty) {
      return null;
    }
    return uri.toString();
  }

  Future<bool> _openPaymentLink(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null ||
        (uri.scheme != 'https' && uri.scheme != 'http') ||
        uri.host.isEmpty ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      _showDepositMessage('Impossible d’ouvrir le lien de paiement.');
      return false;
    }
    return true;
  }

  void _showDepositMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  String _depositStatusLabel() {
    final status = _latestPPayDeposit?['client_status']?.toString();
    return switch (status) {
      'paid' => 'Paiement confirmé',
      'failed' => 'Paiement échoué',
      'processing' => 'Paiement en cours de traitement',
      _ => 'En attente de paiement',
    };
  }

  Widget _ppayDepositStatusCard() {
    final deposit = _latestPPayDeposit;
    if (deposit == null) return const SizedBox.shrink();
    final transactionNumber =
        int.tryParse(deposit['num']?.toString() ?? '');
    final reference = transactionNumber == null
        ? 'en attente'
        : siteTransactionReference('DEP', transactionNumber);
    return Card(
      color: const Color(0xB014181B),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _depositStatusLabel(),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Référence : $reference',
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
        FocusManager.instance.primaryFocus?.unfocus();
      },
      child: Scaffold(
        key: scaffoldKey,
        backgroundColor: FlutterFlowTheme.of(context).primaryText,
        appBar: AppBar(
          backgroundColor: Color(0x8114181B),
          automaticallyImplyLeading: false,
          leading: FlutterFlowIconButton(
            borderColor: Colors.transparent,
            borderRadius: 30.0,
            borderWidth: 1.0,
            buttonSize: 60.0,
            icon: Icon(
              Icons.chevron_left,
              color: Colors.white,
              size: 30.0,
            ),
            onPressed: () async {
              context.pop();
            },
          ),
          title: Text(
            FFLocalizations.of(context).getText(
              'obmi7dzd' /* Recharge */,
            ),
            style: FlutterFlowTheme.of(context).headlineMedium.override(
                  font: GoogleFonts.interTight(
                    fontWeight: FontWeight.w500,
                    fontStyle:
                        FlutterFlowTheme.of(context).headlineMedium.fontStyle,
                  ),
                  color: Colors.white,
                  fontSize: 20.0,
                  letterSpacing: 0.0,
                  fontWeight: FontWeight.w500,
                  fontStyle:
                      FlutterFlowTheme.of(context).headlineMedium.fontStyle,
                ),
          ),
          actions: [],
          centerTitle: true,
          elevation: 2.0,
        ),
        body: Column(
          mainAxisSize: MainAxisSize.max,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                height: 100.0,
                decoration: BoxDecoration(
                  image: DecorationImage(
                    fit: BoxFit.fill,
                    image: Image.asset(
                      'assets/images/17833204806539581969500.jpg',
                    ).image,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.max,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: EdgeInsetsDirectional.fromSTEB(
                            10.0, 0.0, 10.0, 0.0),
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.max,
                            children: [
                              Padding(
                                padding: EdgeInsetsDirectional.fromSTEB(
                                    0.0, 10.0, 0.0, 0.0),
                                child: Row(
                                  mainAxisSize: MainAxisSize.max,
                                  children: [
                                    Expanded(
                                      child: Container(
                                        width: 100.0,
                                        height: 50.0,
                                        decoration: BoxDecoration(
                                          color: Color(0xA514181B),
                                          borderRadius:
                                              BorderRadius.circular(10.0),
                                          border: Border.all(
                                            color: Color(0x8557636C),
                                          ),
                                        ),
                                        child: Padding(
                                          padding:
                                              EdgeInsetsDirectional.fromSTEB(
                                                  10.0, 0.0, 10.0, 0.0),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.max,
                                            children: [
                                              Expanded(
                                                child: Container(
                                                  width: 200.0,
                                                  child: TextFormField(
                                                    controller:
                                                        _model.textController,
                                                    focusNode: _model
                                                        .textFieldFocusNode,
                                                    autofocus: false,
                                                    obscureText: false,
                                                    decoration: InputDecoration(
                                                      isDense: true,
                                                      labelStyle:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .labelMedium
                                                              .override(
                                                                font:
                                                                    GoogleFonts
                                                                        .inter(
                                                                  fontWeight: FlutterFlowTheme.of(
                                                                          context)
                                                                      .labelMedium
                                                                      .fontWeight,
                                                                  fontStyle: FlutterFlowTheme.of(
                                                                          context)
                                                                      .labelMedium
                                                                      .fontStyle,
                                                                ),
                                                                letterSpacing:
                                                                    0.0,
                                                                fontWeight: FlutterFlowTheme.of(
                                                                        context)
                                                                    .labelMedium
                                                                    .fontWeight,
                                                                fontStyle: FlutterFlowTheme.of(
                                                                        context)
                                                                    .labelMedium
                                                                    .fontStyle,
                                                              ),
                                                      hintStyle:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .labelMedium
                                                              .override(
                                                                font:
                                                                    GoogleFonts
                                                                        .inter(
                                                                  fontWeight: FlutterFlowTheme.of(
                                                                          context)
                                                                      .labelMedium
                                                                      .fontWeight,
                                                                  fontStyle: FlutterFlowTheme.of(
                                                                          context)
                                                                      .labelMedium
                                                                      .fontStyle,
                                                                ),
                                                                letterSpacing:
                                                                    0.0,
                                                                fontWeight: FlutterFlowTheme.of(
                                                                        context)
                                                                    .labelMedium
                                                                    .fontWeight,
                                                                fontStyle: FlutterFlowTheme.of(
                                                                        context)
                                                                    .labelMedium
                                                                    .fontStyle,
                                                              ),
                                                      enabledBorder:
                                                          OutlineInputBorder(
                                                        borderSide: BorderSide(
                                                          color:
                                                              Color(0x00000000),
                                                          width: 1.0,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(0.0),
                                                      ),
                                                      focusedBorder:
                                                          OutlineInputBorder(
                                                        borderSide: BorderSide(
                                                          color:
                                                              Color(0x00000000),
                                                          width: 1.0,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(0.0),
                                                      ),
                                                      errorBorder:
                                                          OutlineInputBorder(
                                                        borderSide: BorderSide(
                                                          color: FlutterFlowTheme
                                                                  .of(context)
                                                              .error,
                                                          width: 1.0,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(0.0),
                                                      ),
                                                      focusedErrorBorder:
                                                          OutlineInputBorder(
                                                        borderSide: BorderSide(
                                                          color: FlutterFlowTheme
                                                                  .of(context)
                                                              .error,
                                                          width: 1.0,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(0.0),
                                                      ),
                                                      filled: true,
                                                      fillColor:
                                                          Color(0x6914181B),
                                                    ),
                                                    style: FlutterFlowTheme.of(
                                                            context)
                                                        .bodyMedium
                                                        .override(
                                                          font:
                                                              GoogleFonts.inter(
                                                            fontWeight:
                                                                FontWeight.w500,
                                                            fontStyle:
                                                                FlutterFlowTheme.of(
                                                                        context)
                                                                    .bodyMedium
                                                                    .fontStyle,
                                                          ),
                                                          color: FlutterFlowTheme
                                                                  .of(context)
                                                              .success,
                                                          fontSize: 20.0,
                                                          letterSpacing: 0.0,
                                                          fontWeight:
                                                              FontWeight.w500,
                                                          fontStyle:
                                                              FlutterFlowTheme.of(
                                                                      context)
                                                                  .bodyMedium
                                                                  .fontStyle,
                                                        ),
                                                    textAlign: TextAlign.start,
                                                    keyboardType:
                                                        TextInputType.number,
                                                    onChanged: (_) =>
                                                        _depositAmountEdited =
                                                            true,
                                                    cursorColor:
                                                        FlutterFlowTheme.of(
                                                                context)
                                                            .primaryText,
                                                    validator: _model
                                                        .textControllerValidator
                                                        .asValidator(context),
                                                  ),
                                                ),
                                              ),
                                              Text(
                                                FFLocalizations.of(context)
                                                    .getText(
                                                  'lt9ucz03' /* FCFA */,
                                                ),
                                                style: FlutterFlowTheme.of(
                                                        context)
                                                    .bodyMedium
                                                    .override(
                                                      font: GoogleFonts.inter(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontStyle:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontStyle,
                                                      ),
                                                      color:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .success,
                                                      fontSize: 18.0,
                                                      letterSpacing: 0.0,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      fontStyle:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .bodyMedium
                                                              .fontStyle,
                                                    ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: EdgeInsetsDirectional.fromSTEB(
                                    0.0, 5.0, 0.0, 0.0),
                                child: Row(
                                  mainAxisSize: MainAxisSize.max,
                                  children: [
                                    Text(
                                      FFLocalizations.of(context).getText(
                                        'twefancl' /* Veuillez saisir le montant de ... */,
                                      ),
                                      style: FlutterFlowTheme.of(context)
                                          .bodyMedium
                                          .override(
                                            font: GoogleFonts.inter(
                                              fontWeight:
                                                  FlutterFlowTheme.of(context)
                                                      .bodyMedium
                                                      .fontWeight,
                                              fontStyle:
                                                  FlutterFlowTheme.of(context)
                                                      .bodyMedium
                                                      .fontStyle,
                                            ),
                                            color: FlutterFlowTheme.of(context)
                                                .secondaryText,
                                            fontSize: 13.0,
                                            letterSpacing: 0.0,
                                            fontWeight:
                                                FlutterFlowTheme.of(context)
                                                    .bodyMedium
                                                    .fontWeight,
                                            fontStyle:
                                                FlutterFlowTheme.of(context)
                                                    .bodyMedium
                                                    .fontStyle,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: EdgeInsetsDirectional.fromSTEB(
                                    0.0, 16.0, 0.0, 0.0),
                                child: InkWell(
                                  onTap: _openCountryPicker,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 16,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0x6914181B),
                                      border: Border.all(
                                        color: FlutterFlowTheme.of(context)
                                            .secondaryText,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(
                                          Icons.public,
                                          color: Colors.white70,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            _selectedCountryLabel(),
                                            style: const TextStyle(
                                              color: Colors.white,
                                            ),
                                          ),
                                        ),
                                        const Icon(
                                          Icons.keyboard_arrow_down,
                                          color: Colors.white70,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsetsDirectional.fromSTEB(
                                      0.0, 25.0, 0.0, 0.0),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.max,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: InkWell(
                                          splashColor: Colors.transparent,
                                          focusColor: Colors.transparent,
                                          hoverColor: Colors.transparent,
                                          highlightColor: Colors.transparent,
                                          onTap: () async {
                                            safeSetState(() {
                                              _model.textController?.text =
                                                  _quickDepositAmounts[0]
                                                      .toString();
                                              _depositAmountEdited = true;
                                            });
                                          },
                                          child: Container(
                                            width: 120.0,
                                            height: 45.0,
                                            decoration: BoxDecoration(
                                              color: Color(0x6DBAC5CC),
                                              borderRadius:
                                                  BorderRadius.circular(10.0),
                                            ),
                                            child: Align(
                                              alignment: AlignmentDirectional(
                                                  0.0, 0.0),
                                              child: Text(
                                                _quickDepositAmounts[0]
                                                    .toString(),
                                                style: FlutterFlowTheme.of(
                                                        context)
                                                    .bodyMedium
                                                    .override(
                                                      font: GoogleFonts.inter(
                                                        fontWeight:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontWeight,
                                                        fontStyle:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontStyle,
                                                      ),
                                                      color:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .alternate,
                                                      fontSize: 16.0,
                                                      letterSpacing: 0.0,
                                                      fontWeight:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .bodyMedium
                                                              .fontWeight,
                                                      fontStyle:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .bodyMedium
                                                              .fontStyle,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: InkWell(
                                          splashColor: Colors.transparent,
                                          focusColor: Colors.transparent,
                                          hoverColor: Colors.transparent,
                                          highlightColor: Colors.transparent,
                                          onTap: () async {
                                            safeSetState(() {
                                              _model.textController?.text =
                                                  _quickDepositAmounts[1]
                                                      .toString();
                                              _depositAmountEdited = true;
                                            });
                                          },
                                          child: Container(
                                            width: 120.0,
                                            height: 45.0,
                                            decoration: BoxDecoration(
                                              color: Color(0x6DBAC5CC),
                                              borderRadius:
                                                  BorderRadius.circular(10.0),
                                            ),
                                            child: Align(
                                              alignment: AlignmentDirectional(
                                                  0.0, 0.0),
                                              child: Text(
                                                _quickDepositAmounts[1]
                                                    .toString(),
                                                style: FlutterFlowTheme.of(
                                                        context)
                                                    .bodyMedium
                                                    .override(
                                                      font: GoogleFonts.inter(
                                                        fontWeight:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontWeight,
                                                        fontStyle:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontStyle,
                                                      ),
                                                      color:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .alternate,
                                                      fontSize: 16.0,
                                                      letterSpacing: 0.0,
                                                      fontWeight:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .bodyMedium
                                                              .fontWeight,
                                                      fontStyle:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .bodyMedium
                                                              .fontStyle,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ].divide(SizedBox(width: 5.0)),
                                  ),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsetsDirectional.fromSTEB(
                                    0.0, 15.0, 0.0, 0.0),
                                child: Row(
                                  mainAxisSize: MainAxisSize.max,
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: InkWell(
                                        splashColor: Colors.transparent,
                                        focusColor: Colors.transparent,
                                        hoverColor: Colors.transparent,
                                        highlightColor: Colors.transparent,
                                        onTap: () async {
                                          safeSetState(() {
                                            _model.textController?.text =
                                                _quickDepositAmounts[2]
                                                    .toString();
                                            _depositAmountEdited = true;
                                          });
                                        },
                                        child: Container(
                                          width: 120.0,
                                          height: 45.0,
                                          decoration: BoxDecoration(
                                            color: Color(0x6DBAC5CC),
                                            borderRadius:
                                                BorderRadius.circular(10.0),
                                          ),
                                          child: Align(
                                            alignment:
                                                AlignmentDirectional(0.0, 0.0),
                                            child: Text(
                                              _quickDepositAmounts[2]
                                                  .toString(),
                                              style:
                                                  FlutterFlowTheme.of(context)
                                                      .bodyMedium
                                                      .override(
                                                        font: GoogleFonts.inter(
                                                          fontWeight:
                                                              FlutterFlowTheme.of(
                                                                      context)
                                                                  .bodyMedium
                                                                  .fontWeight,
                                                          fontStyle:
                                                              FlutterFlowTheme.of(
                                                                      context)
                                                                  .bodyMedium
                                                                  .fontStyle,
                                                        ),
                                                        color:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .alternate,
                                                        fontSize: 16.0,
                                                        letterSpacing: 0.0,
                                                        fontWeight:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontWeight,
                                                        fontStyle:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontStyle,
                                                      ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: InkWell(
                                        splashColor: Colors.transparent,
                                        focusColor: Colors.transparent,
                                        hoverColor: Colors.transparent,
                                        highlightColor: Colors.transparent,
                                        onTap: () async {
                                          safeSetState(() {
                                            _model.textController?.text =
                                                _quickDepositAmounts[3]
                                                    .toString();
                                            _depositAmountEdited = true;
                                          });
                                        },
                                        child: Container(
                                          width: 120.0,
                                          height: 45.0,
                                          decoration: BoxDecoration(
                                            color: Color(0x6DBAC5CC),
                                            borderRadius:
                                                BorderRadius.circular(10.0),
                                          ),
                                          child: Align(
                                            alignment:
                                                AlignmentDirectional(0.0, 0.0),
                                            child: Text(
                                              _quickDepositAmounts[3]
                                                  .toString(),
                                              style:
                                                  FlutterFlowTheme.of(context)
                                                      .bodyMedium
                                                      .override(
                                                        font: GoogleFonts.inter(
                                                          fontWeight:
                                                              FlutterFlowTheme.of(
                                                                      context)
                                                                  .bodyMedium
                                                                  .fontWeight,
                                                          fontStyle:
                                                              FlutterFlowTheme.of(
                                                                      context)
                                                                  .bodyMedium
                                                                  .fontStyle,
                                                        ),
                                                        color:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .alternate,
                                                        fontSize: 16.0,
                                                        letterSpacing: 0.0,
                                                        fontWeight:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontWeight,
                                                        fontStyle:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontStyle,
                                                      ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ].divide(SizedBox(width: 5.0)),
                                ),
                              ),
                              Padding(
                                padding: EdgeInsetsDirectional.fromSTEB(
                                    0.0, 35.0, 0.0, 0.0),
                                child: Column(
                                  children: [
                                    SizedBox(
                                      width: double.infinity,
                                      child: FilledButton.icon(
                                        onPressed: _submittingDeposit ||
                                                _registeredCountry == null
                                            ? null
                                            : _submitPpayDeposit,
                                        icon: _submittingDeposit
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              )
                                            : const Icon(
                                                Icons.account_balance_wallet,
                                              ),
                                        label: Text(
                                          _submittingDeposit
                                              ? 'Envoi…'
                                              : 'Demander un dépôt',
                                        ),
                                      ),
                                    ),
                                    if (_latestPPayDeposit != null) ...[
                                      const SizedBox(height: 12),
                                      _ppayDepositStatusCard(),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Color(0x3C14181B),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(20.0),
                          topRight: Radius.circular(20.0),
                        ),
                        border: Border.all(
                          color: Colors.transparent,
                        ),
                      ),
                      child: Padding(
                        padding: EdgeInsetsDirectional.fromSTEB(
                            10.0, 5.0, 10.0, 5.0),
                        child: Row(
                          mainAxisSize: MainAxisSize.max,
                          children: [
                            Expanded(
                              child: Container(
                                width: 100.0,
                                decoration: BoxDecoration(
                                  color: Color(0x0B14181B),
                                  borderRadius: BorderRadius.circular(8.0),
                                  border: Border.all(
                                    color: Color(0x2F57636C),
                                  ),
                                ),
                                child: Padding(
                                  padding: EdgeInsetsDirectional.fromSTEB(
                                      10.0, 10.0, 10.0, 10.0),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.max,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.max,
                                        children: [
                                          Text(
                                            FFLocalizations.of(context).getText(
                                              'kgze67bw' /* Recharge minimale */,
                                            ),
                                            style: FlutterFlowTheme.of(context)
                                                .bodyMedium
                                                .override(
                                                  font: GoogleFonts.inter(
                                                    fontWeight:
                                                        FlutterFlowTheme.of(
                                                                context)
                                                            .bodyMedium
                                                            .fontWeight,
                                                    fontStyle:
                                                        FlutterFlowTheme.of(
                                                                context)
                                                            .bodyMedium
                                                            .fontStyle,
                                                  ),
                                                  color: Color(0xA057636C),
                                                  fontSize: 12.0,
                                                  letterSpacing: 0.0,
                                                  fontWeight:
                                                      FlutterFlowTheme.of(
                                                              context)
                                                          .bodyMedium
                                                          .fontWeight,
                                                  fontStyle:
                                                      FlutterFlowTheme.of(
                                                              context)
                                                          .bodyMedium
                                                          .fontStyle,
                                                ),
                                          ),
                                          Opacity(
                                            opacity: 0.8,
                                            child: Padding(
                                              padding: EdgeInsetsDirectional
                                                  .fromSTEB(5.0, 0.0, 0.0, 0.0),
                                              child: Text(
                                                'FCFA ${_minimumDepositAmount ?? '…'}',
                                                style: FlutterFlowTheme.of(
                                                        context)
                                                    .bodyMedium
                                                    .override(
                                                      font: GoogleFonts.inter(
                                                        fontWeight:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontWeight,
                                                        fontStyle:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontStyle,
                                                      ),
                                                      color: Color(0xFFDDA32B),
                                                      fontSize: 12.0,
                                                      letterSpacing: 0.0,
                                                      fontWeight:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .bodyMedium
                                                              .fontWeight,
                                                      fontStyle:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .bodyMedium
                                                              .fontStyle,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.max,
                                        children: [
                                          Text(
                                            FFLocalizations.of(context).getText(
                                              'ljknng3b' /* Recharge maximale direct */,
                                            ),
                                            style: FlutterFlowTheme.of(context)
                                                .bodyMedium
                                                .override(
                                                  font: GoogleFonts.inter(
                                                    fontWeight:
                                                        FlutterFlowTheme.of(
                                                                context)
                                                            .bodyMedium
                                                            .fontWeight,
                                                    fontStyle:
                                                        FlutterFlowTheme.of(
                                                                context)
                                                            .bodyMedium
                                                            .fontStyle,
                                                  ),
                                                  color: Color(0xA057636C),
                                                  fontSize: 12.0,
                                                  letterSpacing: 0.0,
                                                  fontWeight:
                                                      FlutterFlowTheme.of(
                                                              context)
                                                          .bodyMedium
                                                          .fontWeight,
                                                  fontStyle:
                                                      FlutterFlowTheme.of(
                                                              context)
                                                          .bodyMedium
                                                          .fontStyle,
                                                ),
                                          ),
                                          Opacity(
                                            opacity: 0.8,
                                            child: Padding(
                                              padding: EdgeInsetsDirectional
                                                  .fromSTEB(5.0, 0.0, 0.0, 0.0),
                                              child: Text(
                                                FFLocalizations.of(context)
                                                    .getText(
                                                  'mqe5xi7a' /* FCFA 500 000 */,
                                                ),
                                                style: FlutterFlowTheme.of(
                                                        context)
                                                    .bodyMedium
                                                    .override(
                                                      font: GoogleFonts.inter(
                                                        fontWeight:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontWeight,
                                                        fontStyle:
                                                            FlutterFlowTheme.of(
                                                                    context)
                                                                .bodyMedium
                                                                .fontStyle,
                                                      ),
                                                      color: Color(0xFFDDA32B),
                                                      fontSize: 12.0,
                                                      letterSpacing: 0.0,
                                                      fontWeight:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .bodyMedium
                                                              .fontWeight,
                                                      fontStyle:
                                                          FlutterFlowTheme.of(
                                                                  context)
                                                              .bodyMedium
                                                              .fontStyle,
                                                    ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        FFLocalizations.of(context).getText(
                                          'jzkp4asz' /* Notez que les actifs sont conv... */,
                                        ),
                                        style: FlutterFlowTheme.of(context)
                                            .bodyMedium
                                            .override(
                                              font: GoogleFonts.inter(
                                                fontWeight: FontWeight.normal,
                                                fontStyle:
                                                    FlutterFlowTheme.of(context)
                                                        .bodyMedium
                                                        .fontStyle,
                                              ),
                                              color: Color(0xA057636C),
                                              fontSize: 12.0,
                                              letterSpacing: 0.0,
                                              fontWeight: FontWeight.normal,
                                              fontStyle:
                                                  FlutterFlowTheme.of(context)
                                                      .bodyMedium
                                                      .fontStyle,
                                            ),
                                      ),
                                    ].divide(SizedBox(height: 2.0)),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
