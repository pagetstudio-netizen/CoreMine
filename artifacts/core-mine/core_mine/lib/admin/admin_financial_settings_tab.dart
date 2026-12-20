import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '/backend/supabase/supabase.dart';
import '/custom_code/platform_financial_settings.dart';
import 'admin_style.dart';
import 'admin_support_contact_settings_card.dart';

class AdminFinancialSettingsTab extends StatefulWidget {
  const AdminFinancialSettingsTab({super.key});

  @override
  State<AdminFinancialSettingsTab> createState() =>
      _AdminFinancialSettingsTabState();
}

class _AdminFinancialSettingsTabState extends State<AdminFinancialSettingsTab> {
  final _formKey = GlobalKey<FormState>();
  final _minDeposit = TextEditingController();
  final _minWithdrawal = TextEditingController();
  final _withdrawalFee = TextEditingController();
  final _signupBonus = TextEditingController();
  final _referralLevel1 = TextEditingController();
  final _referralLevel2 = TextEditingController();
  final _referralLevel3 = TextEditingController();
  final _maxWithdrawals = TextEditingController();
  final _startTime = TextEditingController();
  final _endTime = TextEditingController();
  final _timezone = TextEditingController();
  final _processingHours = TextEditingController();

  Set<int> _withdrawalDays = {1, 2, 3, 4, 5, 6, 7};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  static const _dayNames = ['Lun', 'Mar', 'Mer', 'Jeu', 'Ven', 'Sam', 'Dim'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _minDeposit.dispose();
    _minWithdrawal.dispose();
    _withdrawalFee.dispose();
    _signupBonus.dispose();
    _referralLevel1.dispose();
    _referralLevel2.dispose();
    _referralLevel3.dispose();
    _maxWithdrawals.dispose();
    _startTime.dispose();
    _endTime.dispose();
    _timezone.dispose();
    _processingHours.dispose();
    super.dispose();
  }

  int _integer(dynamic value) => int.tryParse(value?.toString() ?? '') ?? 0;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final settings = await PlatformFinancialSettings.load(forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _minDeposit.text = settings['min_deposit_amount'].toString();
        _minWithdrawal.text = settings['min_withdrawal_amount'].toString();
        _withdrawalFee.text = settings['withdrawal_fee_percent'].toString();
        _signupBonus.text =
            (settings['signup_bonus_amount'] ?? 800).toString();
        _referralLevel1.text = settings['referral_level_1_percent'].toString();
        _referralLevel2.text = settings['referral_level_2_percent'].toString();
        _referralLevel3.text = settings['referral_level_3_percent'].toString();
        _maxWithdrawals.text = settings['max_withdrawals_per_day'].toString();
        _startTime.text = settings['withdrawal_start_time'].toString();
        _endTime.text = settings['withdrawal_end_time'].toString();
        _timezone.text = settings['withdrawal_timezone'].toString();
        _processingHours.text =
            settings['withdrawal_processing_hours'].toString();
        final mask = _integer(settings['withdrawal_days_mask']);
        _withdrawalDays = {
          for (var day = 1; day <= 7; day++)
            if ((mask & (1 << (day - 1))) != 0) day,
        };
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger les réglages financiers.';
      });
    }
  }

  String? _validateInteger(
    String? value, {
    required int minimum,
    required int maximum,
    required String label,
  }) {
    final parsed = int.tryParse(value?.trim() ?? '');
    if (parsed == null || parsed < minimum || parsed > maximum) {
      return '$label : valeur entre $minimum et $maximum.';
    }
    return null;
  }

  String? _validateTime(String? value) {
    if (!RegExp(r'^(?:[01]\d|2[0-3]):[0-5]\d$').hasMatch(value?.trim() ?? '')) {
      return 'Utilise le format HH:MM, par exemple 08:00.';
    }
    return null;
  }

  Widget _numberField(
    TextEditingController controller,
    String label, {
    required int minimum,
    required int maximum,
    String? suffix,
  }) =>
      TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        decoration: InputDecoration(labelText: label, suffixText: suffix),
        validator: (value) => _validateInteger(
          value,
          minimum: minimum,
          maximum: maximum,
          label: label,
        ),
      );

  Widget _fieldGrid(List<Widget> fields) => LayoutBuilder(
        builder: (context, constraints) {
          final fieldWidth = constraints.maxWidth >= 640
              ? (constraints.maxWidth - 16) / 2
              : constraints.maxWidth;
          return Wrap(
            spacing: 16,
            runSpacing: 14,
            children: [
              for (final field in fields)
                SizedBox(width: fieldWidth, child: field),
            ],
          );
        },
      );

  Widget _section({
    required IconData icon,
    required String title,
    required String description,
    required Widget child,
  }) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, color: adminTeal),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: adminInk,
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(description, style: const TextStyle(color: adminMuted)),
              const SizedBox(height: 18),
              child,
            ],
          ),
        ),
      );

  Future<void> _save() async {
    if (_formKey.currentState?.validate() != true) return;
    if (_withdrawalDays.isEmpty) {
      setState(() => _error = 'Sélectionne au moins un jour de retrait.');
      return;
    }
    if (_startTime.text.trim().compareTo(_endTime.text.trim()) >= 0) {
      setState(
          () => _error = 'L’heure de fin doit être après l’heure de début.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final daysMask = _withdrawalDays.fold<int>(
      0,
      (mask, day) => mask | (1 << (day - 1)),
    );
    try {
      await SupaFlow.client.rpc(
        'admin_update_platform_financial_settings',
        params: {
          'p_min_deposit_amount': int.parse(_minDeposit.text.trim()),
          'p_min_withdrawal_amount': int.parse(_minWithdrawal.text.trim()),
          'p_withdrawal_fee_percent': int.parse(_withdrawalFee.text.trim()),
          'p_signup_bonus_amount': int.parse(_signupBonus.text.trim()),
          'p_referral_level_1_percent': int.parse(_referralLevel1.text.trim()),
          'p_referral_level_2_percent': int.parse(_referralLevel2.text.trim()),
          'p_referral_level_3_percent': int.parse(_referralLevel3.text.trim()),
          'p_max_withdrawals_per_day': int.parse(_maxWithdrawals.text.trim()),
          'p_withdrawal_days_mask': daysMask,
          'p_withdrawal_start_time': _startTime.text.trim(),
          'p_withdrawal_end_time': _endTime.text.trim(),
          'p_withdrawal_timezone': _timezone.text.trim(),
          'p_withdrawal_processing_hours':
              int.parse(_processingHours.text.trim()),
        },
      );
      PlatformFinancialSettings.invalidate();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Réglages enregistrés.')),
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString().contains('admin_access_code_required')
            ? 'La session administrateur a expiré. Déverrouille le panel à nouveau.'
            : error.toString().contains('invalid_withdrawal_timezone')
                ? 'Le fuseau horaire doit être un identifiant IANA valide.'
                : 'Impossible d’enregistrer les réglages. Vérifie les valeurs.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 980),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Réglages financiers',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        color: adminInk,
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Ces limites et commissions sont enregistrées pour toute la plateforme.',
                  style: TextStyle(color: adminMuted),
                ),
                const SizedBox(height: 18),
                if (_error != null) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F0),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(color: Color(0xFFB54745)),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                _section(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Dépôts et retraits',
                  description:
                      'Les frais sont calculés en pourcentage du montant brut du retrait.',
                  child: _fieldGrid([
                    _numberField(
                      _minDeposit,
                      'Dépôt minimum',
                      minimum: 1,
                      maximum: 1000000000,
                      suffix: 'FCFA',
                    ),
                    _numberField(
                      _minWithdrawal,
                      'Retrait minimum',
                      minimum: 1,
                      maximum: 1000000000,
                      suffix: 'FCFA',
                    ),
                    _numberField(
                      _withdrawalFee,
                      'Frais de retrait',
                      minimum: 0,
                      maximum: 100,
                      suffix: '%',
                    ),
                    _numberField(
                      _signupBonus,
                      'Bonus d’inscription',
                      minimum: 0,
                      maximum: 1000000000,
                      suffix: 'FCFA',
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                _section(
                  icon: Icons.groups_outlined,
                  title: 'Commissions de parrainage',
                  description:
                      'Les taux s’appliquent au premier achat après dépôt validé. Les achats suivants ne déclenchent pas de commission.',
                  child: _fieldGrid([
                    _numberField(
                      _referralLevel1,
                      'Niveau 1',
                      minimum: 0,
                      maximum: 100,
                      suffix: '%',
                    ),
                    _numberField(
                      _referralLevel2,
                      'Niveau 2',
                      minimum: 0,
                      maximum: 100,
                      suffix: '%',
                    ),
                    _numberField(
                      _referralLevel3,
                      'Niveau 3',
                      minimum: 0,
                      maximum: 100,
                      suffix: '%',
                    ),
                  ]),
                ),
                const SizedBox(height: 14),
                _section(
                  icon: Icons.schedule_outlined,
                  title: 'Disponibilité des retraits',
                  description:
                      'Les jours et les horaires sont contrôlés par le serveur, dans le fuseau indiqué.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var index = 0; index < _dayNames.length; index++)
                            FilterChip(
                              label: Text(_dayNames[index]),
                              selected: _withdrawalDays.contains(index + 1),
                              onSelected: (selected) {
                                setState(() {
                                  if (selected) {
                                    _withdrawalDays.add(index + 1);
                                  } else if (_withdrawalDays.length > 1) {
                                    _withdrawalDays.remove(index + 1);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _fieldGrid([
                        TextFormField(
                          controller: _startTime,
                          keyboardType: TextInputType.datetime,
                          decoration: const InputDecoration(
                            labelText: 'Ouverture (HH:MM)',
                          ),
                          validator: _validateTime,
                        ),
                        TextFormField(
                          controller: _endTime,
                          keyboardType: TextInputType.datetime,
                          decoration: const InputDecoration(
                            labelText: 'Fermeture (HH:MM)',
                          ),
                          validator: _validateTime,
                        ),
                        TextFormField(
                          controller: _timezone,
                          decoration: const InputDecoration(
                            labelText: 'Fuseau horaire IANA',
                            hintText: 'Africa/Lome',
                          ),
                          validator: (value) {
                            final timezone = value?.trim() ?? '';
                            if (timezone.isEmpty || timezone.length > 80) {
                              return 'Saisis un fuseau horaire valide.';
                            }
                            // The API validates the IANA timezone identifier.
                            return null;
                          },
                        ),
                        _numberField(
                          _maxWithdrawals,
                          'Nombre maximum de retraits par jour',
                          minimum: 1,
                          maximum: 100,
                        ),
                        _numberField(
                          _processingHours,
                          'Délai de traitement annoncé',
                          minimum: 1,
                          maximum: 720,
                          suffix: 'heures',
                        ),
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
                  ),
                ),
                const SizedBox(height: 24),
                const AdminSupportContactSettingsCard(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
