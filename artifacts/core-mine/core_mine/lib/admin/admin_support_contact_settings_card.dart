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
  final _groupUrlController = TextEditingController();
  bool _enabled = false;
  String _platform = 'telegram';
  bool _groupEnabled = false;
  String _groupPlatform = 'telegram';
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _groupUrlController.dispose();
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
        _groupEnabled = settings['group_enabled'] == true;
        _groupPlatform =
            settings['group_platform'] == 'whatsapp' ? 'whatsapp' : 'telegram';
        _groupUrlController.text = settings['group_url']?.toString() ?? '';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger les réglages du service client.';
      });
    }
  }

  bool _isAllowedUrl(String platform, String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.host.isEmpty) {
      return false;
    }
    final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    final allowedHosts = platform == 'telegram'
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
    final groupUrl = _groupUrlController.text.trim();

    if (_enabled && url.isEmpty) {
      setState(
        () => _error = 'Saisis le lien du service client avant de l’activer.',
      );
      return;
    }
    if (_enabled && url.isNotEmpty && !_isAllowedUrl(_platform, url)) {
      setState(() {
        _error =
            'Le lien du service client doit être un lien HTTPS correspondant au réseau sélectionné.';
      });
      return;
    }
    if (_groupEnabled && groupUrl.isEmpty) {
      setState(
        () => _error = 'Saisis le lien du groupe avant de l’activer.',
      );
      return;
    }
    if (_groupEnabled &&
        groupUrl.isNotEmpty &&
        !_isAllowedUrl(_groupPlatform, groupUrl)) {
      setState(() {
        _error =
            'Le lien du groupe doit être un lien HTTPS correspondant au réseau sélectionné.';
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
          'p_group_enabled': _groupEnabled,
          'p_group_platform': _groupPlatform,
          'p_group_url': groupUrl.isEmpty ? null : groupUrl,
        },
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Service client et groupe enregistrés.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      final message = error.toString();
      setState(() {
        _error = message.contains('admin_access_code_required')
            ? 'La session administrateur a expiré. Déverrouille le panel à nouveau.'
            : 'Impossible d’enregistrer. Vérifie les liens saisis et réessaie.';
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
                    'Service client et groupe officiel',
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
              'Configure le lien direct du service client ainsi que le groupe de discussion officiel affiché sur la page Service client.',
              style: TextStyle(color: adminMuted),
            ),
            const SizedBox(height: 14),
            const Text(
              '1. Contact du service client',
              style: TextStyle(
                color: adminInk,
                fontWeight: FontWeight.w700,
              ),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Activer le bouton Service client'),
              value: _enabled,
              onChanged: _saving
                  ? null
                  : (value) => setState(() {
                        _enabled = value;
                        _error = null;
                      }),
            ),
            DropdownButtonFormField<String>(
              value: _platform,
              decoration: const InputDecoration(
                labelText: 'Réseau du service client',
              ),
              items: const [
                DropdownMenuItem(value: 'telegram', child: Text('Telegram')),
                DropdownMenuItem(value: 'whatsapp', child: Text('WhatsApp')),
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
                labelText: 'Lien du service client',
                hintText: 'https://t.me/... ou https://wa.me/...',
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Divider(height: 1, color: adminBorder),
            ),
            const Text(
              '2. Groupe de discussion officiel',
              style: TextStyle(
                color: adminInk,
                fontWeight: FontWeight.w700,
              ),
            ),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: const Text('Activer le bouton du groupe'),
              value: _groupEnabled,
              onChanged: _saving
                  ? null
                  : (value) => setState(() {
                        _groupEnabled = value;
                        _error = null;
                      }),
            ),
            DropdownButtonFormField<String>(
              value: _groupPlatform,
              decoration: const InputDecoration(
                labelText: 'Réseau du groupe',
              ),
              items: const [
                DropdownMenuItem(value: 'telegram', child: Text('Telegram')),
                DropdownMenuItem(value: 'whatsapp', child: Text('WhatsApp')),
              ],
              onChanged: _saving
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() {
                        _groupPlatform = value;
                        _error = null;
                      });
                    },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _groupUrlController,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Lien du groupe de discussion',
                hintText: 'https://t.me/... ou https://chat.whatsapp.com/...',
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
                label: Text(_saving ? 'Enregistrement…' : 'Enregistrer'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
