import 'package:flutter/material.dart';
import '/backend/supabase/supabase.dart';
import 'admin_style.dart';
import 'admin_user_id.dart';

Future<void> showAdminUserProfile(BuildContext context, String userId) =>
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => Theme(
        data: adminTheme(Theme.of(context)),
        child: AdminUserProfileSheet(userId: userId),
      ),
    );

class AdminUserProfileSheet extends StatefulWidget {
  const AdminUserProfileSheet({super.key, required this.userId, this.load});
  final String userId;
  final Future<Map<String, dynamic>> Function()? load;

  @override
  State<AdminUserProfileSheet> createState() => _AdminUserProfileSheetState();
}

class _AdminUserProfileSheetState extends State<AdminUserProfileSheet> {
  late Future<Map<String, dynamic>> _profile;

  @override
  void initState() {
    super.initState();
    _profile = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    if (widget.load != null) return widget.load!();
    final result = await SupaFlow.client.rpc(
      'admin_get_user_profile',
      params: {'p_user_id': widget.userId},
    );
    return Map<String, dynamic>.from(result as Map);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .88,
        child: Column(
          children: [
            ListTile(
              title: const Text(
                'Profil de l’utilisateur',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              trailing: IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AdminUserId(userId: widget.userId),
            ),
            const Divider(height: 1),
            Expanded(
              child: FutureBuilder<Map<String, dynamic>>(
                future: _profile,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return AdminEmptyState(
                      icon: Icons.error_outline,
                      title: 'Profil indisponible',
                      message:
                          'Vérifie ton accès administrateur et réessaie. Si ton code a expiré, déverrouille à nouveau le panel.',
                      action: OutlinedButton(
                        onPressed: () => setState(() {
                          _profile = _load();
                        }),
                        child: const Text('Réessayer'),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return AdminProfileDetails(data: snapshot.data!);
                },
              ),
            ),
          ],
        ),
      );
}

class AdminProfileDetails extends StatelessWidget {
  const AdminProfileDetails({super.key, required this.data});
  final Map<String, dynamic> data;

  static const _labels = {
    'account_phone': 'Numéro du compte (inscription)',
    'phone': 'Numéro du compte (connexion)',
    'telephone': 'Téléphone',
    'whatsapp': 'WhatsApp',
    'pays': 'Pays (indicatif)',
    'role': 'Rôle',
    'is_banned': 'Compte banni',
    'withdrawal_blocked': 'Retrait bloqué',
    'require_referral_for_withdrawal': 'Inviter un ami requis pour retrait',
    'code_invitation': 'Code d’invitation',
    'code_parrain': 'Code du parrain',
    'solde': 'Solde',
    'solde_bonus': 'Solde bonus',
    'tt_recharge': 'Dépôts cumulés',
    'tt_retrait': 'Retraits cumulés',
    'tt_revenu': 'Revenus cumulés',
    'tt_machine': 'Montant machines',
    'valeur_produits': 'Valeur des produits achetés',
    'niveau_cm': 'Niveau Core Mine',
    'revenu_auj': 'Revenu du jour',
    'uv_lv1': 'Filleuls niveau 1',
    'uv_lv2': 'Filleuls niveau 2',
    'uv_lv3': 'Filleuls niveau 3',
    'benef_lv1': 'Commissions niveau 1',
    'benef_lv2': 'Commissions niveau 2',
    'benef_lv3': 'Commissions niveau 3',
    'TT_benefice': 'Commissions totales',
    'has_purchased_product': 'Produit déjà acheté',
    'created_at': 'Création du compte',
    'last_sign_in_at': 'Dernière activité',
    'nom_client': 'Titulaire du compte de retrait',
    'numero': 'Numéro du compte de retrait',
    'methode': 'Opérateur de retrait',
  };

  String _value(dynamic value) {
    if (value == null || value == '') return 'Non renseigné';
    if (value is bool) return value ? 'Oui' : 'Non';
    if (value == 'promoter') return 'Promoteur';
    if (value == 'admin') return 'Administrateur';
    if (value == 'user') return 'Utilisateur';
    return value.toString();
  }

  String _date(dynamic raw) {
    final parsed = DateTime.tryParse(raw?.toString() ?? '');
    return parsed == null
        ? 'Date inconnue'
        : parsed.toLocal().toString().substring(0, 16);
  }

  @override
  Widget build(BuildContext context) {
    final profile = data['profile'] is Map
        ? Map<String, dynamic>.from(data['profile'] as Map)
        : null;
    final account = data['account'] is Map
        ? Map<String, dynamic>.from(data['account'] as Map)
        : null;
    final bankcard = data['bankcard'] is Map
        ? Map<String, dynamic>.from(data['bankcard'] as Map)
        : null;
    final history = data['bankcard_history'] is List
        ? (data['bankcard_history'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];

    final isPromoter = profile?['role'] == 'promoter';

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      children: [
        if (isPromoter) ...[
          const Wrap(
            spacing: 8,
            children: [
              AdminBadge(
                label: 'Promoteur',
                color: Color(0xFF80611E),
                icon: Icons.campaign_outlined,
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        for (final section in [
          ('Profil et activité', profile),
          ('Connexion', account),
          ('Compte de retrait lié', bankcard),
        ]) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              section.$1,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: adminTeal,
              ),
            ),
          ),
          if (section.$2 == null)
            const Text('Non renseigné')
          else
            for (final entry in section.$2!.entries)
              if (entry.key == 'parrain_id')
                if (entry.value != null)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Parrain',
                        style: TextStyle(color: adminMuted, fontSize: 12),
                      ),
                      AdminUserId(userId: entry.value.toString()),
                    ],
                  )
                else
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text('Parrain : Aucun'),
                  )
              else if (_labels.containsKey(entry.key))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _labels[entry.key]!,
                        style: const TextStyle(color: adminMuted, fontSize: 12),
                      ),
                      const SizedBox(height: 3),
                      SelectableText(_value(entry.value)),
                    ],
                  ),
                ),
        ],
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text(
            'Historique des modifications de carte bancaire',
            style: TextStyle(fontWeight: FontWeight.w700, color: adminTeal),
          ),
        ),
        if (history.isEmpty)
          const Text('Aucune modification enregistrée.')
        else
          for (final item in history)
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_date(item['created_at'])} · IP : ${item['ip_address'] ?? 'inconnue'}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: adminInk,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Numéro : ${item['old_numero'] ?? 'Aucun'} → ${item['new_numero'] ?? '—'}',
                    ),
                    Text(
                      'Opérateur : ${item['old_methode'] ?? 'Aucun'} → ${item['new_methode'] ?? '—'}',
                    ),
                    Text(
                      'Titulaire : ${item['old_nom_client'] ?? 'Aucun'} → ${item['new_nom_client'] ?? '—'}',
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}
