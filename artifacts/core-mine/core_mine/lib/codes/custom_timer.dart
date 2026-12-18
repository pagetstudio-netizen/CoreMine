// Automatic FlutterFlow imports
import '/flutter_flow/ff_builtin_enums.dart';
import '/backend/supabase/supabase.dart';
import '/flutter_flow/flutter_flow_theme.dart';
import '/flutter_flow/flutter_flow_util.dart';
import '/custom_code/widgets/index.dart'; // Imports other custom widgets
import '/custom_code/actions/index.dart'; // Imports custom actions
import '/flutter_flow/custom_functions.dart'; // Imports custom functions
import 'package:flutter/material.dart';
// Begin custom widget code
// DO NOT REMOVE OR MODIFY THE CODE ABOVE!

import '/custom_code/widgets/index.dart';
import '/custom_code/actions/index.dart';
import '/flutter_flow/custom_functions.dart';

import 'dart:async';

class CustomTimer extends StatefulWidget {
  const CustomTimer({
    super.key,
    this.width,
    this.height,
    required this.targetDate,
    this.onComplete,
    this.textColor,
    this.fontSize,
    this.bold,
  });

  final double? width;
  final double? height;

  /// Date et heure de fin du compte à rebours
  final DateTime targetDate;

  /// Action FlutterFlow exécutée lorsque le compte à rebours atteint zéro
  final Future Function()? onComplete;

  /// Couleur du texte
  final Color? textColor;

  /// Taille du texte
  final double? fontSize;

  /// Texte en gras ou non
  final bool? bold;

  @override
  State<CustomTimer> createState() => _CustomTimerState();
}

class _CustomTimerState extends State<CustomTimer> {
  Timer? _timer;

  Duration _remaining = Duration.zero;

  bool _completed = false;

  @override
  void initState() {
    super.initState();

    _updateRemaining();

    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        _updateRemaining();
      },
    );
  }

  void _updateRemaining() {
    if (!mounted) return;

    final DateTime now = DateTime.now();

    final Duration difference = widget.targetDate.difference(now);

    if (difference <= Duration.zero) {
      setState(() {
        _remaining = Duration.zero;
      });

      if (!_completed) {
        _completed = true;

        _timer?.cancel();

        final callback = widget.onComplete;

        if (callback != null) {
          callback();
        }
      }

      return;
    }

    setState(() {
      _remaining = difference;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _twoDigits(int number) {
    return number.toString().padLeft(2, '0');
  }

  @override
  Widget build(BuildContext context) {
    final int days = _remaining.inDays;

    final int hours = _remaining.inHours % 24;

    final int minutes = _remaining.inMinutes % 60;

    final int seconds = _remaining.inSeconds % 60;

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: Center(
        child: Text(
          '${days}J '
          '${_twoDigits(hours)}h:'
          '${_twoDigits(minutes)}m:'
          '${_twoDigits(seconds)}s',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: widget.textColor ??
                const Color.fromRGBO(
                  255,
                  216,
                  23,
                  1,
                ),
            fontSize: widget.fontSize ?? 15.0,
            fontWeight:
                (widget.bold ?? true) ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}
// Set your widget name, define your parameter, and then add the
// boilerplate code using the `</>` button on the right!
