import 'package:flutter/material.dart';

import '/backend/supabase/supabase.dart';
import 'admin_style.dart';

class AdminSupportContactSettingsCard extends StatefulWidget {
  const AdminSupportContactSettingsCard({super.key});

  @override
  State<AdminSupportContactSettingsCard> createState() =>
      _AdminSupportContactSettingsCardState();
}

class _AdminSupportContactSettingsCardState
    extends State<AdminSupportContactSettingsCard> {
  final _urlController = TextEditingController();
  bool _enabled = false;
  bool _loading = true;
  bool _saving = false;
  String _platform = 'telegram';
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final result =
          await SupaFlow.client.rpc('admin_get_support_contact_settings');
      final settings = result is Map
          ? Map<String, dynamic>.from(result)
          : <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        _enabled = settings['enabled'] == true;
        _platform =
            settings['platform'] == 'whatsapp' ? 'whatsapp' : 'telegram';
        _urlController.text = settings['url']?.toString() ?? '';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger le contact du service client.';
      });
    }
  }

  bool _isAllowedUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.host.isEmpty) {
      return false;
    }
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    final allowedHosts = _platform == 'telegram'
        ? {'t.me', 'telegram.me'}
        : {
            'wa.me',
            'api.whatsapp.com',
            'chat.whatsapp.com',
            'whatsapp.com',
            'www.whatsapp.com',
          };
    return value.length <= 500 && allowedHosts.contains(host);
  }

  Future<void> _save() async {
    final url = _urlController.text.trim();
    if (_enabled && url.isEmpty) {
      setState(() => _error = 'Saisis un lien avant d’activer le bouton.');
      return;
    }
    if (_enabled && url.isNotEmpty && !_isAllowedUrl(url)) {
      setState(() {
        _error = 'Utilise un lien HTTPS correspondant au réseau sélectionné.';
      });
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await SupaFlow.client.rpc(
        'admin_update_support_contact',
        params: {
          'p_enabled': _enabled,
          'p_platform': _platform,
          'p_url': url.isEmpty ? null : url,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contact du service client enregistré.')),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString();
      setState(() {
        _error = message.contains('admin_access_code_required')
            ? 'La session administrateur a expiré. Déverrouille le panel à nouveau.'
            : 'Impossible d’enregistrer le contact. Vérifie le lien et réessaie.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.support_agent_outlined, color: adminTeal),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Service client',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: adminInk,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            const Text(
              'Choisis WhatsApp ou Telegram, puis configure le lien affiché aux utilisateurs.',
              style: TextStyle(color: adminMuted),
            ),
            const SizedBox(height: 12),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Afficher le bouton aux utilisateurs'),
              value: _enabled,
              onChanged: _saving
                  ? null
                  : (value) => setState(() {
                        _enabled = value;
                        _error = null;
                      }),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _platform,
              decoration: const InputDecoration(labelText: 'Réseau social'),
              items: const [
                DropdownMenuItem(
                  value: 'telegram',
                  child: Text('Telegram'),
                ),
                DropdownMenuItem(
                  value: 'whatsapp',
                  child: Text('WhatsApp'),
                ),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() {
                        _platform = value;
                        _error = null;
                      });
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _urlController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Lien du contact ou du canal',
                hintText: 'Colle ici le lien fourni par l’administrateur',
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(color: Color(0xFFB54745)),
              ),
            ],
            const SizedBox(height: 16),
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
                label: Text(
                    _saving ? 'Enregistrement…' : 'Enregistrer le contact'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
