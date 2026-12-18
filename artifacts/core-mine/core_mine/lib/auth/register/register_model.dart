import '/auth/supabase_auth/auth_util.dart';
import '/backend/supabase/supabase.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/flutter_flow/flutter_flow_widgets.dart';
import '/notifications/pays/pays_widget.dart';
import 'dart:ui';
import '/custom_code/actions/index.dart' as actions;
import '/flutter_flow/random_data_util.dart' as random_data;
import '/index.dart';
import 'register_widget.dart' show RegisterWidget;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

class RegisterModel extends FlutterFlowModel<RegisterWidget> {
  ///  State fields for stateful widgets in this page.

  // State field(s) for num widget.
  FocusNode? numFocusNode;
  TextEditingController? numTextController;
  String? Function(BuildContext, String?)? numTextControllerValidator;
  // State field(s) for mp widget.
  FocusNode? mpFocusNode;
  TextEditingController? mpTextController;
  late bool mpVisibility;
  String? Function(BuildContext, String?)? mpTextControllerValidator;
  // State field(s) for confirm widget.
  FocusNode? confirmFocusNode;
  TextEditingController? confirmTextController;
  late bool confirmVisibility;
  String? Function(BuildContext, String?)? confirmTextControllerValidator;
  // State field(s) for invitation widget.
  FocusNode? invitationFocusNode;
  TextEditingController? invitationTextController;
  String? Function(BuildContext, String?)? invitationTextControllerValidator;
  // State field(s) for verif widget.
  FocusNode? verifFocusNode;
  TextEditingController? verifTextController;
  String? Function(BuildContext, String?)? verifTextControllerValidator;

  @override
  void initState(BuildContext context) {
    mpVisibility = false;
    confirmVisibility = false;
  }

  @override
  void dispose() {
    numFocusNode?.dispose();
    numTextController?.dispose();

    mpFocusNode?.dispose();
    mpTextController?.dispose();

    confirmFocusNode?.dispose();
    confirmTextController?.dispose();

    invitationFocusNode?.dispose();
    invitationTextController?.dispose();

    verifFocusNode?.dispose();
    verifTextController?.dispose();
  }
}
