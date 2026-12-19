import 'package:flutter/material.dart';

import '/backend/supabase/supabase.dart';
import 'admin_style.dart';

class AdminCountrySettingsTab extends StatefulWidget {
  const AdminCountrySettingsTab({super.key});

  @override
  State<AdminCountrySettingsTab> createState() =>
      _AdminCountrySettingsTabState();
}

class _AdminCountrySettingsTabState extends State<AdminCountrySettingsTab> {
  List<Map<String, dynamic>> _countries = [];
  List<Map<String, dynamic>> _operators = [];
  int? _selectedCountryId;
  bool _loadingCountries = true;
  bool _loadingOperators = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCountries();
  }

  Future<void> _loadCountries({int? selectId}) async {
    setState(() {
      _loadingCountries = true;
      _error = null;
    });
    try {
      final result = await SupaFlow.client.rpc('admin_list_countries');
      final rows = (result as List)
          .map((row) => Map<String, dynamic>.from(row as Map))
          .toList();
      final nextId = selectId ??
          (_selectedCountryId != null &&
                  rows.any((row) => _id(row['id']) == _selectedCountryId)
              ? _selectedCountryId
              : rows.isEmpty
                  ? null
                  : _id(rows.first['id']));
      if (!mounted) return;
      setState(() {
        _countries = rows;
        _selectedCountryId = nextId;
        _loadingCountries = false;
      });
      if (nextId != null) await _loadOperators(nextId);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingCountries = false;
        _error = 'Impossible de charger les pays.';
      });
    }
  }

  Future<void> _loadOperators(int countryId) async {
    setState(() {
      _loadingOperators = true;
      _error = null;
    });
    try {
      final result = await SupaFlow.client.rpc(
        'admin_list_country_operators',
        params: {'p_country_id': countryId},
      );
      if (!mounted) return;
      setState(() {
        _operators = (result as List)
            .map((row) => Map<String, dynamic>.from(row as Map))
            .toList();
        _loadingOperators = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingOperators = false;
        _error = 'Impossible de charger les opérateurs.';
      });
    }
  }

  int? _id(dynamic value) => int.tryParse(value?.toString() ?? '');

  bool _enabled(dynamic value) => value == true || value?.toString() == 'true';

  String _text(dynamic value) => value?.toString().trim() ?? '';

  Future<void> _editCountry([Map<String, dynamic>? country]) async {
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController(text: _text(country?['nom']));
    final iso = TextEditingController(text: _text(country?['code_iso']));
    final callingCode =
        TextEditingController(text: _text(country?['indicatif']));
    final currency = TextEditingController(text: _text(country?['devise']));
    final symbol =
        TextEditingController(text: _text(country?['symbole_devise']));
    var enabled = country == null || _enabled(country['disponibilite']);
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(country == null ? 'Ajouter un pays' : 'Modifier le pays'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _field(name, 'Nom du pays', validator: _required),
                    const SizedBox(height: 10),
                    _field(
                      iso,
                      'Code ISO à deux lettres',
                      validator: (value) =>
                          RegExp(r'^[A-Za-z]{2}$').hasMatch(value?.trim() ?? '')
                              ? null
                              : 'Saisis deux lettres, par exemple CM.',
                    ),
                    const SizedBox(height: 10),
                    _field(
                      callingCode,
                      'Indicatif téléphonique',
                      validator: (value) => RegExp(r'^\+?[0-9]{1,4}$')
                              .hasMatch(value?.trim() ?? '')
                          ? null
                          : 'Saisis un indicatif valide.',
                    ),
                    const SizedBox(height: 10),
                    _field(
                      currency,
                      'Code de devise',
                      validator: (value) =>
                          RegExp(r'^[A-Za-z]{3}$').hasMatch(value?.trim() ?? '')
                              ? null
                              : 'Saisis trois lettres, par exemple XAF.',
                    ),
                    const SizedBox(height: 10),
                    _field(symbol, 'Symbole affiché', validator: _required),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Pays disponible sur la plateforme'),
                      value: enabled,
                      onChanged: (value) =>
                          setDialogState(() => enabled = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                Navigator.pop(dialogContext, {
                  'p_country_id': country == null ? null : _id(country['id']),
                  'p_name': name.text.trim(),
                  'p_iso_code': iso.text.trim().toUpperCase(),
                  'p_calling_code': callingCode.text.trim(),
                  'p_currency_code': currency.text.trim().toUpperCase(),
                  'p_currency_symbol': symbol.text.trim(),
                  'p_enabled': enabled,
                });
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    iso.dispose();
    callingCode.dispose();
    currency.dispose();
    symbol.dispose();
    if (values == null) return;

    await _runSave(() async {
      final id = await SupaFlow.client.rpc(
        'admin_save_country',
        params: values,
      );
      await _loadCountries(selectId: _id(id));
    });
  }

  String? _required(String? value) => value == null || value.trim().isEmpty
      ? 'Ce champ est obligatoire.'
      : null;

  Widget _field(
    TextEditingController controller,
    String label, {
    String? Function(String?)? validator,
  }) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        validator: validator,
        textCapitalization: TextCapitalization.words,
      );

  Future<void> _editOperator([Map<String, dynamic>? operator]) async {
    final countryId = _selectedCountryId;
    if (countryId == null) return;
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController(text: _text(operator?['reseau']));
    final logo = TextEditingController(text: _text(operator?['logo']));
    final paymentLink =
        TextEditingController(text: _text(operator?['lien_paiement']));
    final depositNumber =
        TextEditingController(text: _text(operator?['numero_depot']));
    var enabled = operator == null || _enabled(operator['diponibilite']);
    final values = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            operator == null ? 'Ajouter un opérateur' : 'Modifier l’opérateur',
          ),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _field(name, 'Nom de l’opérateur', validator: _required),
                    const SizedBox(height: 10),
                    _field(logo, 'URL du logo (facultatif)'),
                    const SizedBox(height: 10),
                    _field(paymentLink, 'Lien de paiement (facultatif)'),
                    const SizedBox(height: 10),
                    _field(depositNumber, 'Numéro de dépôt (facultatif)'),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Opérateur disponible'),
                      value: enabled,
                      onChanged: (value) =>
                          setDialogState(() => enabled = value),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() != true) return;
                Navigator.pop(dialogContext, {
                  'p_operator_id':
                      operator == null ? null : _id(operator['id']),
                  'p_country_id': countryId,
                  'p_name': name.text.trim(),
                  'p_logo': logo.text.trim().isEmpty ? null : logo.text.trim(),
                  'p_payment_link': paymentLink.text.trim().isEmpty
                      ? null
                      : paymentLink.text.trim(),
                  'p_deposit_number': depositNumber.text.trim().isEmpty
                      ? null
                      : depositNumber.text.trim(),
                  'p_enabled': enabled,
                });
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    logo.dispose();
    paymentLink.dispose();
    depositNumber.dispose();
    if (values == null) return;

    await _runSave(() async {
      await SupaFlow.client.rpc(
        'admin_save_country_operator',
        params: values,
      );
      await _loadOperators(countryId);
      await _loadCountries(selectId: countryId);
    });
  }

  Future<void> _setCountryEnabled(
    Map<String, dynamic> country,
    bool enabled,
  ) async {
    final countryId = _id(country['id']);
    if (countryId == null) return;
    if (!enabled) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Désactiver ce pays ?'),
          content: Text(
            'Les nouveaux inscrits ne pourront plus choisir ${_text(country['nom'])}. Les profils existants seront conservés.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Désactiver'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await _runSave(() async {
      await SupaFlow.client.rpc(
        'admin_set_country_enabled',
        params: {'p_country_id': countryId, 'p_enabled': enabled},
      );
      await _loadCountries(selectId: countryId);
    });
  }

  Future<void> _setOperatorEnabled(
    Map<String, dynamic> operator,
    bool enabled,
  ) async {
    final operatorId = _id(operator['id']);
    final countryId = _selectedCountryId;
    if (operatorId == null || countryId == null) return;
    await _runSave(() async {
      await SupaFlow.client.rpc(
        'admin_set_country_operator_enabled',
        params: {'p_operator_id': operatorId, 'p_enabled': enabled},
      );
      await _loadOperators(countryId);
      await _loadCountries(selectId: countryId);
    });
  }

  Future<void> _runSave(Future<void> Function() action) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) {
        setState(() => _error = _friendlyError(error));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _friendlyError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('last_active_country_required')) {
      return 'Au moins un pays doit rester disponible.';
    }
    if (message.contains('country_iso_code_already_exists')) {
      return 'Ce code ISO est déjà utilisé.';
    }
    if (message.contains('operator_already_exists_for_country')) {
      return 'Cet opérateur existe déjà pour ce pays.';
    }
    if (message.contains('admin_access_code_required') ||
        message.contains('admin_only')) {
      return 'La session administrateur a expiré. Déverrouillez le panel à nouveau.';
    }
    if (message.contains('invalid_operator_settings')) {
      return 'Vérifiez le nom, les URL et le numéro de dépôt.';
    }
    return 'L’enregistrement a échoué. Vérifiez les champs et réessayez.';
  }

  @override
  Widget build(BuildContext context) {
    final selected = _countries.where(
      (country) => _id(country['id']) == _selectedCountryId,
    );
    final selectedCountry = selected.isEmpty ? null : selected.first;
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        padding: EdgeInsets.all(constraints.maxWidth < 600 ? 14 : 22),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Pays disponibles',
                  style: TextStyle(
                    color: adminInk,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _saving ? null : () => _editCountry(),
                icon: const Icon(Icons.add),
                label: const Text('Ajouter'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Les pays désactivés restent dans la base, mais ne sont plus proposés aux nouveaux utilisateurs.',
            style: TextStyle(color: adminMuted),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _message(_error!, isError: true),
          ],
          if (_loadingCountries)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_countries.isEmpty)
            _message('Aucun pays configuré. Ajoutez le premier pays.')
          else ...[
            const SizedBox(height: 16),
            for (final country in _countries) _countryCard(country),
          ],
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: Text(
                  selectedCountry == null
                      ? 'Opérateurs'
                      : 'Opérateurs — ${_text(selectedCountry['nom'])}',
                  style: const TextStyle(
                    color: adminInk,
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _saving || selectedCountry == null
                    ? null
                    : () => _editOperator(),
                icon: const Icon(Icons.add),
                label: const Text('Ajouter'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Le numéro de dépôt et le lien de paiement sont facultatifs et peuvent être configurés ici.',
            style: TextStyle(color: adminMuted),
          ),
          if (_loadingOperators)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (selectedCountry != null && _operators.isEmpty)
            _message('Aucun opérateur. Ajoutez un moyen de paiement.')
          else
            for (final operator in _operators) _operatorCard(operator),
          if (_saving)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: LinearProgressIndicator(),
            ),
        ],
      ),
    );
  }

  Widget _countryCard(Map<String, dynamic> country) {
    final id = _id(country['id']);
    final selected = id == _selectedCountryId;
    final enabled = _enabled(country['disponibilite']);
    final code = _text(country['code_iso']);
    final currency =
        '${_text(country['devise'])} · ${_text(country['symbole_devise'])}';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: id == null
            ? null
            : () {
                setState(() => _selectedCountryId = id);
                _loadOperators(id);
              },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                selected ? Icons.radio_button_checked : Icons.public,
                color: selected ? adminTeal : adminMuted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_text(country['nom'])} ${code.isEmpty ? '' : '· $code'}',
                      style: const TextStyle(
                        color: adminInk,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${_text(country['indicatif'])} · $currency · ${_text(country['active_operator_count'])} opérateur(s) actif(s)',
                      style: const TextStyle(color: adminMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Modifier le pays',
                onPressed: _saving ? null : () => _editCountry(country),
                icon: const Icon(Icons.edit_outlined),
              ),
              Switch.adaptive(
                value: enabled,
                onChanged: _saving
                    ? null
                    : (value) => _setCountryEnabled(country, value),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _operatorCard(Map<String, dynamic> operator) {
    final enabled = _enabled(operator['diponibilite']);
    final logo = _text(operator['logo']);
    final details = [
      if (_text(operator['numero_depot']).isNotEmpty)
        'Dépôt : ${_text(operator['numero_depot'])}',
      if (_text(operator['lien_paiement']).isNotEmpty) 'Lien configuré',
      if (!enabled) 'Désactivé',
    ];
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: adminMint,
              foregroundImage: logo.isEmpty ? null : NetworkImage(logo),
              child: logo.isEmpty
                  ? const Icon(Icons.account_balance_wallet_outlined)
                  : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _text(operator['reseau']),
                    style: const TextStyle(
                      color: adminInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details.join(' · '),
                      style: const TextStyle(color: adminMuted, fontSize: 12),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Modifier l’opérateur',
              onPressed: _saving ? null : () => _editOperator(operator),
              icon: const Icon(Icons.edit_outlined),
            ),
            Switch.adaptive(
              value: enabled,
              onChanged: _saving
                  ? null
                  : (value) => _setOperatorEnabled(operator, value),
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(String text, {bool isError = false}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isError ? const Color(0xFFFFEEEE) : adminMint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: isError ? const Color(0xFF9B2C2C) : adminTeal,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}
