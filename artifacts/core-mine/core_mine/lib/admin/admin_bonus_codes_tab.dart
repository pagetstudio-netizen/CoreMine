import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '/backend/supabase/supabase.dart';
import 'admin_style.dart';
import '/custom_code/country_runtime.dart';

typedef BonusCodeListLoader = Future<List<Map<String, dynamic>>> Function();
typedef BonusCodeCreator = Future<Map<String, dynamic>> Function({
  required int amount,
  required int maxActivations,
  String? code,
});
typedef BonusCodeDeleter = Future<bool> Function(String codeId);

/// Admin management screen for issuing and disabling bonus codes.
class AdminBonusCodesTab extends StatefulWidget {
  const AdminBonusCodesTab({
    super.key,
    this.loadCodes,
    this.createCode,
    this.deleteCode,
  });

  /// RPC overrides keep the screen easy to test without an initialized client.
  final BonusCodeListLoader? loadCodes;
  final BonusCodeCreator? createCode;
  final BonusCodeDeleter? deleteCode;

  @override
  State<AdminBonusCodesTab> createState() => _AdminBonusCodesTabState();
}

class _AdminBonusCodesTabState extends State<AdminBonusCodesTab> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _maxController = TextEditingController();
  final _codeController = TextEditingController();

  List<Map<String, dynamic>> _codes = [];
  bool _loading = true;
  bool _creating = false;
  String? _error;
  String? _formError;
  String? _deletingId;

  @override
  void initState() {
    super.initState();
    _loadCodes();
  }

  @override
  void dispose() {
    _amountController.dispose();
    _maxController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _requestCodes() async {
    if (widget.loadCodes != null) return widget.loadCodes!();
    final result = await SupaFlow.client.rpc('admin_list_bonus_codes');
    return (result as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .toList();
  }

  Future<void> _loadCodes() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _requestCodes();
      if (!mounted) return;
      setState(() {
        _codes = result;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger les codes bonus.';
      });
    }
  }

  Future<Map<String, dynamic>> _create({
    required int amount,
    required int maxActivations,
    String? code,
  }) async {
    if (widget.createCode != null) {
      return widget.createCode!(
        amount: amount,
        maxActivations: maxActivations,
        code: code,
      );
    }
    final result = await SupaFlow.client.rpc(
      'admin_create_bonus_code',
      params: {
        'p_amount': amount,
        'p_max_activations': maxActivations,
        'p_code': code,
      },
    );
    return Map<String, dynamic>.from(result as Map);
  }

  Future<bool> _delete(String id) async {
    if (widget.deleteCode != null) return widget.deleteCode!(id);
    final result = await SupaFlow.client.rpc(
      'admin_delete_bonus_code',
      params: {'p_code_id': id},
    );
    return result == true;
  }

  Future<void> _submitCreate() async {
    if (_creating ||
        _deletingId != null ||
        !_formKey.currentState!.validate()) {
      return;
    }
    setState(() {
      _creating = true;
      _formError = null;
    });
    try {
      await _create(
        amount: int.parse(_amountController.text.trim()),
        maxActivations: int.parse(_maxController.text.trim()),
        code: _codeController.text.trim().isEmpty
            ? null
            : _codeController.text.trim().toUpperCase(),
      );
      if (!mounted) return;
      _amountController.clear();
      _maxController.clear();
      _codeController.clear();
      await _loadCodes();
    } catch (error) {
      if (mounted) {
        setState(() {
          _formError = _friendlyAdminError(error);
          _creating = false;
        });
      }
    } finally {
      if (mounted && _creating) setState(() => _creating = false);
    }
  }

  String _friendlyAdminError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('bonus_code_exists')) {
      return 'Ce code existe déjà. Choisissez-en un autre.';
    }
    return 'La création a échoué. Vérifiez les informations puis réessayez.';
  }

  Future<void> _confirmDelete(Map<String, dynamic> code) async {
    if (_creating || _deletingId != null) return;
    final codeId = code['id']?.toString() ?? '';
    if (codeId.isEmpty) return;
    final label = code['code']?.toString() ?? 'ce code';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Désactiver ce code ?'),
        content: Text(
          'Le code $label ne pourra plus être utilisé. Les bonus déjà crédités ne seront pas annulés.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB54745),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Désactiver'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _deletingId = codeId;
      _error = null;
    });
    try {
      final deleted = await _delete(codeId);
      if (!mounted) return;
      if (!deleted) {
        setState(() {
          _deletingId = null;
          _error = 'Le code n’a pas pu être désactivé.';
        });
        return;
      }
      await _loadCodes();
    } catch (_) {
      if (mounted) {
        setState(() {
          _deletingId = null;
          _error = 'Impossible de désactiver ce code. Réessayez.';
        });
      }
    } finally {
      if (mounted && _deletingId != null) setState(() => _deletingId = null);
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Code copié dans le presse-papiers.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _formatAmount(dynamic raw) {
    final value = int.tryParse(raw?.toString() ?? '') ?? 0;
    final digits = value.toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write(' ');
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final busy = _creating || _deletingId != null;
    return LayoutBuilder(
      builder: (context, constraints) => ListView(
        padding: EdgeInsets.all(constraints.maxWidth < 600 ? 14 : 22),
        children: [
          _buildCreatePanel(busy),
          const SizedBox(height: 20),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Codes existants',
                  style: TextStyle(
                    color: adminInk,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Actualiser',
                onPressed: busy || _loading ? null : _loadCodes,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (_loading)
            const _BonusCodesLoading()
          else if (_error != null)
            _buildErrorState()
          else if (_codes.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: AdminEmptyState(
                  icon: Icons.confirmation_number_outlined,
                  title: 'Aucun code bonus',
                  message: 'Créez un code pour lancer une campagne.',
                ),
              ),
            )
          else
            ..._codes.map((code) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: _buildCodeCard(code, busy),
                )),
        ],
      ),
    );
  }

  Widget _buildCreatePanel(bool busy) => Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Créer un code bonus',
                  style: TextStyle(
                    color: adminInk,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                const Text(
                  'Définissez le montant et le nombre maximal d’utilisations.',
                  style: TextStyle(color: adminMuted, height: 1.4),
                ),
                const SizedBox(height: 16),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 540;
                    final amountField = TextFormField(
                      controller: _amountController,
                      enabled: !busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'Montant du bonus',
                        suffixText: CountryRuntime.currencySymbol,
                      ),
                      validator: (value) => _positiveIntegerError(
                        value,
                        minimum: 1,
                        maximum: 1000000000,
                        message:
                            'Saisissez un montant entre 1 et 1 000 000 000 ${CountryRuntime.currencySymbol}.',
                      ),
                    );
                    final maxField = TextFormField(
                      controller: _maxController,
                      enabled: !busy,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration:
                          const InputDecoration(labelText: 'Activations max.'),
                      validator: (value) => _positiveIntegerError(
                        value,
                        minimum: 1,
                        maximum: 1000000,
                        message: 'Saisissez une limite entre 1 et 1 000 000.',
                      ),
                    );
                    if (compact) {
                      return Column(
                        children: [
                          amountField,
                          const SizedBox(height: 11),
                          maxField,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: amountField),
                        const SizedBox(width: 12),
                        Expanded(child: maxField),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 11),
                TextFormField(
                  controller: _codeController,
                  enabled: !busy,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Code personnalisé (facultatif)',
                    hintText: 'Laisser vide pour générer automatiquement',
                  ),
                  validator: (value) {
                    final code = value?.trim();
                    if (code == null || code.isEmpty) return null;
                    final normalized = code.toUpperCase();
                    if (!RegExp(r'^[A-Z0-9-]{8,32}$').hasMatch(normalized)) {
                      return 'Utilisez 8 à 32 caractères : lettres, chiffres ou tirets.';
                    }
                    return null;
                  },
                ),
                if (_formError != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _formError!,
                    style: const TextStyle(
                      color: Color(0xFFB54745),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: busy ? null : _submitCreate,
                    icon: _creating
                        ? const SizedBox(
                            width: 17,
                            height: 17,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.add_rounded, size: 19),
                    label: Text(_creating ? 'Création…' : 'Créer le code'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  String? _positiveIntegerError(
    String? raw, {
    required int minimum,
    required int maximum,
    required String message,
  }) {
    final value = int.tryParse(raw?.trim() ?? '');
    return value == null || value < minimum || value > maximum ? message : null;
  }

  Widget _buildErrorState() => Card(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              const Icon(Icons.cloud_off_outlined, color: adminMuted, size: 30),
              const SizedBox(height: 9),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: adminInk),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _loading ? null : _loadCodes,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Réessayer'),
              ),
            ],
          ),
        ),
      );

  Widget _buildCodeCard(Map<String, dynamic> code, bool busy) {
    final codeText = code['code']?.toString() ?? '—';
    final used = int.tryParse(code['activation_count']?.toString() ?? '0') ?? 0;
    final maximum =
        int.tryParse(code['max_activations']?.toString() ?? '0') ?? 0;
    final isActive = code['active'] != false;
    final date = DateTime.tryParse(code['created_at']?.toString() ?? '');
    final dateLabel = date == null
        ? ''
        : '${date.toLocal().day.toString().padLeft(2, '0')}/'
            '${date.toLocal().month.toString().padLeft(2, '0')}/'
            '${date.toLocal().year}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 8, 13),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: const BoxDecoration(
                color: adminMint,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.confirmation_number_outlined,
                  color: adminTeal, size: 21),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 5,
                    children: [
                      SelectableText(
                        codeText,
                        style: const TextStyle(
                          color: adminInk,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.25,
                        ),
                      ),
                      AdminBadge(
                        label: isActive ? 'Actif' : 'Inactif',
                        color: isActive ? adminTeal : adminMuted,
                        icon: isActive
                            ? Icons.check_circle_outline
                            : Icons.block_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      Text(
                        '${_formatAmount(code['amount'])} ${CountryRuntime.currencySymbol}',
                        style: const TextStyle(
                          color: adminTeal,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        '$used / $maximum utilisations',
                        style: const TextStyle(color: adminMuted, fontSize: 12),
                      ),
                      if (dateLabel.isNotEmpty)
                        Text(
                          dateLabel,
                          style:
                              const TextStyle(color: adminMuted, fontSize: 12),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Copier le code',
              onPressed: busy ? null : () => _copyCode(codeText),
              icon: const Icon(Icons.copy_rounded, size: 19),
            ),
            IconButton(
              tooltip: 'Désactiver le code',
              onPressed: busy || !isActive ? null : () => _confirmDelete(code),
              icon: _deletingId == code['id']?.toString()
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline_rounded,
                      color: Color(0xFFB54745), size: 21),
            ),
          ],
        ),
      ),
    );
  }
}

class _BonusCodesLoading extends StatelessWidget {
  const _BonusCodesLoading();

  @override
  Widget build(BuildContext context) => Column(
        children: List.generate(
          3,
          (_) => Container(
            height: 76,
            margin: const EdgeInsets.only(bottom: 9),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: adminBorder),
            ),
            child: const Padding(
              padding: EdgeInsets.all(17),
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: 0.55,
                  child: LinearProgressIndicator(
                    minHeight: 5,
                    backgroundColor: adminMint,
                    color: adminTeal,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
