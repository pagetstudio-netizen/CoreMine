import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '/backend/supabase/supabase.dart';
import '/menu/home/home_widget.dart';
import 'balance_admin_widget.dart';

String _normalizeRoute(String raw) {
  final trimmed = raw.trim().replaceAll(RegExp(r'^/+|/+$'), '');
  return trimmed.isEmpty ? '/' : '/$trimmed';
}

Future<void> openSecretAdminPanel(BuildContext context) async {
  try {
    final result = await SupaFlow.client.rpc('get_admin_panel_route');
    final route = result is Map ? result['route']?.toString().trim() ?? '' : '';
    if (!context.mounted) return;
    if (route.isEmpty || !route.startsWith('/')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'La route secrète du panel administrateur n’est pas configurée.',
          ),
        ),
      );
      return;
    }
    await context.push(_normalizeRoute(route));
  } catch (error) {
    if (!context.mounted) return;
    final text = error.toString();
    if (text.contains('admin_route_not_configured')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Configure le secret ADMIN_PANEL_ROUTE pour ouvrir le panel administrateur.',
          ),
        ),
      );
      return;
    }
    // Ne pas exposer d'informations aux non-administrateurs.
  }
}

class SecretAdminRouteGate extends StatefulWidget {
  const SecretAdminRouteGate({super.key, required this.requestedPath});

  final String requestedPath;

  @override
  State<SecretAdminRouteGate> createState() => _SecretAdminRouteGateState();
}

class _SecretAdminRouteGateState extends State<SecretAdminRouteGate> {
  late final Future<bool> _authorizedFuture;

  @override
  void initState() {
    super.initState();
    _authorizedFuture = _verifySecretRoute();
  }

  Future<bool> _verifySecretRoute() async {
    final requested = _normalizeRoute(widget.requestedPath);
    final lower = requested.toLowerCase();
    if (lower == '/' || lower == '/admin' || lower.startsWith('/admin/')) {
      return false;
    }
    try {
      final result = await SupaFlow.client.rpc('get_admin_panel_route');
      final route =
          result is Map ? result['route']?.toString().trim() ?? '' : '';
      if (route.isEmpty) return false;
      return requested == _normalizeRoute(route);
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _authorizedFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data == true) {
          return const BalanceAdminWidget();
        }
        return const HomeWidget();
      },
    );
  }
}
