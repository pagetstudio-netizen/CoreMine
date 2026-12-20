import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '/backend/supabase/supabase.dart';
import 'admin_dashboard_tab.dart';
import 'admin_requests_tab.dart';
import 'admin_style.dart';
import 'admin_support_chat_tab.dart';
import 'admin_users_tab.dart';
import 'admin_country_settings_tab.dart';
import 'admin_financial_settings_tab.dart';

class BalanceAdminWidget extends StatefulWidget {
  const BalanceAdminWidget({super.key});

  static const String routeName = 'balanceAdmin';
  static const String routePath = '/admin/balances';

  @override
  State<BalanceAdminWidget> createState() => _BalanceAdminWidgetState();
}

class _BalanceAdminWidgetState extends State<BalanceAdminWidget> {
  late Future<_AdminAccessState> _adminFuture;
  final TextEditingController _codeController = TextEditingController();
  final TextEditingController _confirmCodeController = TextEditingController();
  Timer? _lockTimer;
  bool _unlocked = false;
  bool _working = false;
  int _dashboardRevision = 0;

  @override
  void initState() {
    super.initState();
    _adminFuture = _checkAdmin();
  }

  @override
  void dispose() {
    _lockTimer?.cancel();
    _codeController.dispose();
    _confirmCodeController.dispose();
    super.dispose();
  }

  Future<_AdminAccessState> _checkAdmin() async {
    final isAdmin =
        await SupaFlow.client.rpc('is_balance_admin_member') == true;
    if (!isAdmin) return _AdminAccessState.denied;
    final hasCode = await SupaFlow.client.rpc('admin_has_access_code') == true;
    return hasCode ? _AdminAccessState.locked : _AdminAccessState.needsSetup;
  }

  Future<void> _verifyCode() async {
    final code = _codeController.text.trim();
    if (!_validCode(code)) {
      _showMessage('Saisis ton code personnel à 6 chiffres.');
      return;
    }

    setState(() => _working = true);
    try {
      final verified = await SupaFlow.client.rpc(
        'admin_verify_access_code',
        params: {'p_code': code},
      );
      if (verified != true) {
        _showMessage(
          'Code incorrect ou accès temporairement verrouillé après plusieurs essais.',
        );
        return;
      }
      if (mounted) {
        _startAdminSession();
      }
    } on PostgrestException catch (error) {
      _showMessage(error.code == '429'
          ? 'Trop de tentatives. Accès verrouillé pendant 15 minutes.'
          : error.code == '42501'
              ? 'Accès réservé aux administrateurs.'
              : 'Impossible de vérifier le code. Réessaie.');
    } catch (_) {
      _showMessage('Impossible de vérifier le code. Réessaie.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _setAccessCode() async {
    final code = _codeController.text.trim();
    final confirmation = _confirmCodeController.text.trim();
    if (!_validCode(code)) {
      _showMessage('Le code doit contenir exactement 6 chiffres.');
      return;
    }
    if (code != confirmation) {
      _showMessage('Les deux codes ne correspondent pas.');
      return;
    }

    setState(() => _working = true);
    try {
      final saved = await SupaFlow.client.rpc(
        'admin_enroll_access_code',
        params: {'p_code': code},
      );
      if (saved != true) {
        _adminFuture = _checkAdmin();
        _showMessage(
          'Un code existe déjà pour ce compte. Actualise la page et saisis-le.',
        );
        return;
      }
      _adminFuture = Future.value(_AdminAccessState.locked);
      _codeController.clear();
      _confirmCodeController.clear();
      if (mounted) {
        _startAdminSession();
        _showMessage('Code personnel enregistré.');
      }
    } catch (_) {
      _adminFuture = _checkAdmin();
      _showMessage('Impossible d’enregistrer le code. Réessaie.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _changeAccessCode() async {
    final currentController = TextEditingController();
    final nextController = TextEditingController();
    final confirmController = TextEditingController();
    final codes = await showDialog<List<String>>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Modifier mon code administrateur'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _codeInput(currentController, 'Code actuel'),
            const SizedBox(height: 12),
            _codeInput(nextController, 'Nouveau code à 6 chiffres'),
            const SizedBox(height: 12),
            _codeInput(confirmController, 'Confirmer le nouveau code'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, [
              currentController.text.trim(),
              nextController.text.trim(),
              confirmController.text.trim(),
            ]),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (codes == null) {
      currentController.dispose();
      nextController.dispose();
      confirmController.dispose();
      return;
    }

    if (!_validCode(codes[0]) ||
        !_validCode(codes[1]) ||
        codes[1] != codes[2]) {
      _showMessage('Vérifie le code actuel et les deux nouveaux codes.');
      currentController.dispose();
      nextController.dispose();
      confirmController.dispose();
      return;
    }

    setState(() => _working = true);
    try {
      final changed = await SupaFlow.client.rpc(
        'admin_change_access_code',
        params: {'p_current_code': codes[0], 'p_new_code': codes[1]},
      );
      if (changed == true) {
        _startAdminSession();
        _showMessage('Code administrateur modifié.');
      } else {
        _showMessage(
            'Code actuel incorrect ou accès temporairement verrouillé.');
      }
    } on PostgrestException catch (error) {
      _showMessage(error.code == '429'
          ? 'Trop de tentatives. Accès verrouillé pendant 15 minutes.'
          : error.code == '42501'
              ? 'Accès réservé aux administrateurs.'
              : 'Impossible de modifier le code. Réessaie.');
    } catch (_) {
      _showMessage('Impossible de modifier le code. Réessaie.');
    } finally {
      currentController.dispose();
      nextController.dispose();
      confirmController.dispose();
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _changeOwnPassword() async {
    final currentController = TextEditingController();
    final nextController = TextEditingController();
    final confirmController = TextEditingController();
    try {
      final values = await showDialog<List<String>>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Modifier mon mot de passe'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: currentController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Mot de passe actuel',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nextController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Nouveau mot de passe (min. 8 caractères)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Confirmer le nouveau mot de passe',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, [
                currentController.text,
                nextController.text,
                confirmController.text,
              ]),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      );
      if (values == null) return;
      if (values[0].isEmpty || values[1].length < 8 || values[1] != values[2]) {
        _showMessage(
          'Vérifiez le mot de passe actuel et saisissez au moins 8 caractères identiques.',
        );
        return;
      }
      setState(() => _working = true);
      await SupaFlow.client.rpc(
        'admin_change_own_password',
        params: {
          'p_current_password': values[0],
          'p_new_password': values[1],
        },
      );
      _showMessage('Mot de passe administrateur modifié.');
    } catch (error) {
      _showMessage(
        error.toString().contains('invalid_current_password')
            ? 'Mot de passe actuel incorrect.'
            : 'Impossible de modifier le mot de passe. Réessayez.',
      );
    } finally {
      currentController.dispose();
      nextController.dispose();
      confirmController.dispose();
      if (mounted) setState(() => _working = false);
    }
  }

  bool _validCode(String code) => RegExp(r'^\d{6}$').hasMatch(code);

  void _startAdminSession() {
    if (!mounted) return;
    _lockTimer?.cancel();
    setState(() => _unlocked = true);
    _lockTimer = Timer(const Duration(minutes: 15), () {
      if (!mounted) return;
      setState(() {
        _unlocked = false;
        _codeController.clear();
        _confirmCodeController.clear();
      });
      _showMessage('La session administrateur a expiré.');
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _codeInput(TextEditingController controller, String label) =>
      TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        obscureText: true,
        maxLength: 6,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(6),
        ],
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          counterText: '',
        ),
      );

  Widget _verificationGate({required bool setup}) {
    return Theme(
      data: adminTheme(Theme.of(context)),
      child: Scaffold(
        backgroundColor: adminCanvas,
        appBar: AppBar(title: const Text('Accès administrateur')),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 62,
                            height: 62,
                            decoration: BoxDecoration(
                              color: adminMint,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Icon(
                              Icons.verified_user_outlined,
                              size: 30,
                              color: adminTeal,
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          setup
                              ? 'Créer votre code administrateur'
                              : 'Accès réservé aux administrateurs',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                color: adminInk,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          setup
                              ? 'Choisissez un code personnel de 6 chiffres. Il sera demandé à chaque nouvel accès au panel.'
                              : 'Saisis ton code personnel à 6 chiffres.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .bodyMedium
                              ?.copyWith(color: adminMuted, height: 1.5),
                        ),
                        const SizedBox(height: 24),
                        _codeInput(
                          _codeController,
                          setup
                              ? 'Code personnel (6 chiffres)'
                              : 'Code administrateur',
                        ),
                        if (setup) ...[
                          const SizedBox(height: 12),
                          _codeInput(
                            _confirmCodeController,
                            'Confirmer le code',
                          ),
                        ],
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: _working
                              ? null
                              : setup
                                  ? _setAccessCode
                                  : _verifyCode,
                          child: _working
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  setup
                                      ? 'Enregistrer le code'
                                      : 'Déverrouiller',
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _adminPanel() => Theme(
        data: adminTheme(Theme.of(context)),
        child: DefaultTabController(
          length: 7,
          child: Builder(
            builder: (panelContext) {
              final controller = DefaultTabController.of(panelContext);
              final compact = MediaQuery.sizeOf(panelContext).width < 720;
              return Scaffold(
                backgroundColor: adminCanvas,
                appBar: AppBar(
                  toolbarHeight: 68,
                  title: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: adminTeal,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.diamond_outlined,
                          color: Colors.white,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'CoreMine',
                            style: Theme.of(panelContext)
                                .textTheme
                                .titleMedium
                                ?.copyWith(
                                  color: adminInk,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          Text(
                            'PANEL ADMINISTRATEUR',
                            style: Theme.of(panelContext)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: adminMuted,
                                  letterSpacing: 0.9,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      tooltip: 'Modifier mon mot de passe',
                      onPressed: _working ? null : _changeOwnPassword,
                      icon: const Icon(Icons.lock_reset_outlined),
                    ),
                    IconButton(
                      tooltip: 'Modifier mon code administrateur',
                      onPressed: _working ? null : _changeAccessCode,
                      icon: const Icon(Icons.key_outlined),
                    ),
                    IconButton(
                      tooltip: 'Actualiser le tableau de bord',
                      onPressed: () => setState(() => _dashboardRevision++),
                      icon: const Icon(Icons.refresh),
                    ),
                    const SizedBox(width: 8),
                  ],
                  bottom: compact
                      ? null
                      : const PreferredSize(
                          preferredSize: Size.fromHeight(56),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TabBar(
                              isScrollable: true,
                              tabs: [
                                Tab(
                                  icon: Icon(Icons.dashboard_outlined),
                                  text: 'Tableau de bord',
                                ),
                                Tab(
                                  icon: Icon(Icons.south_west),
                                  text: 'Dépôts',
                                ),
                                Tab(
                                  icon: Icon(Icons.north_east),
                                  text: 'Retraits',
                                ),
                                Tab(
                                  icon: Icon(Icons.people_outline),
                                  text: 'Utilisateurs',
                                ),
                                Tab(
                                  icon: Icon(Icons.forum_outlined),
                                  text: 'Support',
                                ),
                                Tab(
                                  icon: Icon(Icons.public_outlined),
                                  text: 'Pays & opérateurs',
                                ),
                                Tab(
                                  icon: Icon(Icons.tune_outlined),
                                  text: 'Réglages',
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                body: TabBarView(
                  children: [
                    AdminDashboardTab(key: ValueKey(_dashboardRevision)),
                    AdminDepositsTab(onChanged: _refreshDashboard),
                    AdminWithdrawalsTab(onChanged: _refreshDashboard),
                    AdminUsersTab(onChanged: _refreshDashboard),
                    const AdminSupportChatTab(),
                    const AdminCountrySettingsTab(),
                    const AdminFinancialSettingsTab(),
                  ],
                ),
                bottomNavigationBar: compact
                    ? AnimatedBuilder(
                        animation: controller,
                        builder: (context, _) => NavigationBar(
                          selectedIndex: controller.index,
                          onDestinationSelected: controller.animateTo,
                          labelBehavior:
                              NavigationDestinationLabelBehavior.onlyShowSelected,
                          destinations: const [
                            NavigationDestination(
                              icon: Icon(Icons.dashboard_outlined),
                              selectedIcon: Icon(Icons.dashboard),
                              label: 'Accueil',
                            ),
                            NavigationDestination(
                              icon: Icon(Icons.south_west),
                              label: 'Dépôts',
                            ),
                            NavigationDestination(
                              icon: Icon(Icons.north_east),
                              label: 'Retraits',
                            ),
                            NavigationDestination(
                              icon: Icon(Icons.people_outline),
                              selectedIcon: Icon(Icons.people),
                              label: 'Comptes',
                            ),
                            NavigationDestination(
                              icon: Icon(Icons.forum_outlined),
                              selectedIcon: Icon(Icons.forum),
                              label: 'Support',
                            ),
                            NavigationDestination(
                              icon: Icon(Icons.public_outlined),
                              selectedIcon: Icon(Icons.public),
                              label: 'Pays',
                            ),
                            NavigationDestination(
                              icon: Icon(Icons.tune_outlined),
                              selectedIcon: Icon(Icons.tune),
                              label: 'Réglages',
                            ),
                          ],
                        ),
                      )
                    : null,
              );
            },
          ),
        ),
      );

  void _refreshDashboard() {
    if (mounted) setState(() => _dashboardRevision++);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_AdminAccessState>(
        future: _adminFuture,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Scaffold(
              body: Center(
                child:
                    Text('Impossible de vérifier les droits administrateur.'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.data == _AdminAccessState.denied) {
            return const Scaffold(
              body: Center(child: Text('Accès administrateur requis.')),
            );
          }
          return _unlocked
              ? _adminPanel()
              : _verificationGate(
                  setup: snapshot.data == _AdminAccessState.needsSetup,
                );
        },
      );
}

enum _AdminAccessState { denied, needsSetup, locked }
