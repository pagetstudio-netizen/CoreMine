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
      'admin_get_user_profile', params: {'p_user_id': widget.userId});
    return Map<String, dynamic>.from(result as Map);
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .86,
        child: Column(
          children: [
            ListTile(
              title: const Text('Profil de l’utilisateur',
                  style: TextStyle(fontWeight: FontWeight.w700)),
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
    'num': 'Numéro de profil', 'created_at': 'Création du profil',
    'email': 'E-mail', 'pays': 'Pays', 'whatsapp': 'WhatsApp',
    'telephone': 'Téléphone', 'role': 'Rôle', 'is_banned': 'Compte banni',
    'code_invitation': 'Code d’invitation', 'code_parrain': 'Code du parrain',
    'solde': 'Solde', 'solde_bonus': 'Solde bonus',
    'tt_recharge': 'Dépôts cumulés', 'tt_retrait': 'Retraits cumulés',
    'tt_revenu': 'Revenus cumulés', 'tt_machine': 'Montant machines',
    'niveau_cm': 'Niveau Core Mine', 'revenu_auj': 'Revenu du jour',
    'revenu_auj_jour': 'Date du revenu du jour',
    'revenu_hash': 'Revenu hash', 'valeur_produits': 'Valeur des produits',
    'revenu_minage': 'Revenu de minage', 'valeur_minage': 'Valeur de minage',
    'tt_revenucumule': 'Total des revenus cumulés',
    'uv_lv1': 'Filleuls niveau 1', 'uv_lv2': 'Filleuls niveau 2',
    'uv_lv3': 'Filleuls niveau 3', 'tt_parrainage': 'Total parrainage',
    'point_lotterie': 'Points de loterie', 'bonus_reçu': 'Bonus reçu',
    'bonus_claimed_on': 'Dernier bonus réclamé',
    'bonus_streak_day': 'Jour de la série bonus',
    'benef_lv1': 'Bénéfices niveau 1', 'benef_lv2': 'Bénéfices niveau 2',
    'benef_lv3': 'Bénéfices niveau 3', 'TT_benefice': 'Bénéfices totaux',
    'has_purchased_product': 'Produit déjà acheté',
    'last_sign_in_at': 'Dernière connexion',
    'email_confirmed_at': 'E-mail confirmé le',
    'banned_until': 'Banni jusqu’au',
    'nom_client': 'Titulaire du compte de retrait',
    'numero': 'Numéro du compte de retrait', 'methode': 'Méthode de retrait',
  };

  String _value(dynamic value) => value == null || value == ''
      ? 'Non renseigné'
      : value is bool
          ? (value ? 'Oui' : 'Non')
          : value.toString();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          for (final section in [
            ('Profil et activité', data['profile']),
            ('Connexion', data['account']),
            ('Compte de retrait lié', data['bankcard']),
          ]) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(section.$1,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: adminTeal)),
            ),
            if (section.$2 == null)
              const Text('Non renseigné')
            else
              for (final entry in (section.$2 as Map).entries)
                if (entry.key == 'id' || entry.key == 'parrain_id')
                  if (entry.value != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.key == 'id' ? 'Utilisateur' : 'Parrain'),
                        AdminUserId(userId: entry.value.toString()),
                      ],
                    )
                  else
                    const Text('Parrain : Non renseigné')
                else if (_labels.containsKey(entry.key))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_labels[entry.key]!,
                            style: const TextStyle(
                                color: adminMuted, fontSize: 12)),
                        const SizedBox(height: 3),
                        SelectableText(_value(entry.value)),
                      ],
                    ),
                  ),
          ],
        ],
      );
}
