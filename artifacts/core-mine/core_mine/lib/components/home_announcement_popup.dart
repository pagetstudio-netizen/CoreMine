import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '/backend/supabase/supabase.dart';
import '/custom_code/platform_financial_settings.dart';
import '/flutter_flow/flutter_flow_util.dart';

bool _homeAnnouncementPopupOpen = false;

Future<void> showHomeAnnouncementPopup(BuildContext context) async {
  if (_homeAnnouncementPopupOpen || !context.mounted) return;
  _homeAnnouncementPopupOpen = true;
  try {
    Map<String, dynamic> supportConfig = const {};
    int signupBonus = 800;
    try {
      final supportRaw = await SupaFlow.client.rpc('support_contact_config');
      if (supportRaw is Map) {
        supportConfig = Map<String, dynamic>.from(supportRaw);
      }
    } catch (_) {}
    try {
      final settings = await PlatformFinancialSettings.load();
      final rawBonus = settings['signup_bonus_amount'];
      signupBonus = int.tryParse(rawBonus?.toString() ?? '') ?? 800;
    } catch (_) {}

    if (!context.mounted) return;

    final supportUrl = supportConfig['url']?.toString().trim() ?? '';
    final supportEnabled =
        supportConfig['enabled'] == true && supportUrl.isNotEmpty;
    final groupPlatform =
        supportConfig['group_platform'] == 'whatsapp' ? 'whatsapp' : 'telegram';
    final groupUrl = supportConfig['group_url']?.toString().trim() ?? '';
    final groupEnabled =
        supportConfig['group_enabled'] == true && groupUrl.isNotEmpty;

    final groupLabel = groupPlatform == 'whatsapp'
        ? 'Rejoindre le groupe officiel WhatsApp'
        : 'Rejoindre la chaîne officielle Telegram';

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.72),
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1A1E26), Color(0xFF101319)],
                  ),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFFF2B90C),
                    width: 1.5,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x66000000),
                      blurRadius: 24,
                      offset: Offset(0, 12),
                    ),
                  ],
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Text(
                          'Bienvenue sur CoreMine',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.inter(
                            color: const Color(0xFFFFE267),
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Center(
                        child: Text(
                          'Membres CoreMine :',
                          style: GoogleFonts.inter(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (signupBonus > 0) ...[
                        Text(
                          '1. Les nouveaux membres reçoivent automatiquement un bonus d’inscription de $signupBonus FCFA dès la création de leur compte.',
                          style: GoogleFonts.inter(
                            color: Colors.white.withValues(alpha: 0.92),
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (groupEnabled) ...[
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${signupBonus > 0 ? '2' : '1'}. Cliquez ici : ',
                              style: GoogleFonts.inter(
                                color: Colors.white.withValues(alpha: 0.92),
                                fontSize: 13.5,
                                height: 1.45,
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () async {
                                await launchURL(groupUrl);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                  horizontal: 2,
                                ),
                                child: Text(
                                  '[ $groupLabel ]',
                                  style: GoogleFonts.inter(
                                    color: groupPlatform == 'whatsapp'
                                        ? const Color(0xFF4ADE80)
                                        : const Color(0xFF38BDF8),
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    decoration: TextDecoration.underline,
                                    decorationColor: groupPlatform == 'whatsapp'
                                        ? const Color(0xFF4ADE80)
                                        : const Color(0xFF38BDF8),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (supportEnabled) ...[
                        InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () async {
                            await launchURL(supportUrl);
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '${(signupBonus > 0 ? 1 : 0) + (groupEnabled ? 1 : 0) + 1}. [ Contacter le service client officiel ]',
                              style: GoogleFonts.inter(
                                color: const Color(0xFFFFD84D),
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                decoration: TextDecoration.underline,
                                decorationColor: const Color(0xFFFFD84D),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.center,
                        child: SizedBox(
                          height: 36,
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFF2B90C),
                              foregroundColor: const Color(0xFF0B0D12),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 28,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                            ),
                            onPressed: () => Navigator.of(dialogContext).pop(),
                            child: Text(
                              'Fermer',
                              style: GoogleFonts.inter(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Positioned(
                top: -12,
                right: -10,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => Navigator.of(dialogContext).pop(),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1F242D),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFF2B90C),
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(
                      Icons.close,
                      color: Colors.white,
                      size: 17,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  } finally {
    _homeAnnouncementPopupOpen = false;
  }
}
