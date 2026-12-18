import 'package:flutter/material.dart';

import '/flutter_flow/flutter_flow_language_selector.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/flutter_flow_util.dart';

class AuthLanguageSelector extends StatelessWidget {
  const AuthLanguageSelector({super.key});

  @override
  Widget build(BuildContext context) {
    final locale = FFLocalizations.of(context).languageCode;

    return FlutterFlowLanguageSelector(
      width: 112,
      height: 36,
      currentLanguage:
          FFLocalizations.languages().contains(locale) ? locale : 'fr',
      languages: FFLocalizations.languages(),
      hideFlags: true,
      backgroundColor: Colors.transparent,
      borderColor: Colors.transparent,
      dropdownColor: const Color(0xFF252525),
      dropdownIconColor: FlutterFlowTheme.of(context).secondaryBackground,
      textStyle: FlutterFlowTheme.of(context).bodyMedium.override(
            color: FlutterFlowTheme.of(context).secondaryBackground,
            fontSize: 13,
          ),
      onChanged: (language) => setAppLanguage(context, language),
    );
  }
}
