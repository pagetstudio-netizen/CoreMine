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

class AnimatedProgressBar extends StatefulWidget {
  const AnimatedProgressBar({
    super.key,
    this.width,
    this.height,
    this.duration = 10,
    this.backgroundColor,
    this.progressColor,
    this.borderRadius = 12,
    this.endText = "Chargement terminé",
    this.textColor,
    this.textSize = 18,
  });

  final double? width;
  final double? height;

  /// Durée de l'animation en secondes
  final int duration;

  /// Couleur du fond
  final Color? backgroundColor;

  /// Couleur de la progression
  final Color? progressColor;

  /// Rayon des bords
  final double borderRadius;

  /// Texte affiché à la fin
  final String endText;

  /// Couleur du texte final
  final Color? textColor;

  /// Taille du texte
  final double textSize;

  @override
  State<AnimatedProgressBar> createState() => _AnimatedProgressBarState();
}

class _AnimatedProgressBarState extends State<AnimatedProgressBar>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  bool finished = false;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: Duration(seconds: widget.duration),
    );

    _controller.forward().whenComplete(() {
      if (!mounted) return;

      setState(() {
        finished = true;
      });
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width ?? 300,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 400),
        child: finished
            ? Center(
                key: const ValueKey("text"),
                child: Text(
                  widget.endText,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: widget.textColor ??
                        FlutterFlowTheme.of(context).primaryText,
                    fontSize: widget.textSize,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              )
            : ClipRRect(
                key: const ValueKey("progress"),
                borderRadius: BorderRadius.circular(widget.borderRadius),
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    return LinearProgressIndicator(
                      value: _controller.value,
                      minHeight: widget.height ?? 12,
                      backgroundColor:
                          widget.backgroundColor ?? Colors.grey.shade300,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        widget.progressColor ??
                            FlutterFlowTheme.of(context).primary,
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}
// Set your widget name, define your parameter, and then add the
// boilerplate code using the `</>` button on the right!
