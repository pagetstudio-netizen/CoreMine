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

class ProgressBarWithAction extends StatefulWidget {
  const ProgressBarWithAction({
    super.key,
    this.width,
    this.height,
    required this.progress,
    this.maxProgress = 100.0,
    this.backgroundColor,
    this.progressColor,
    this.borderRadius = 10.0,
    this.animationDuration = 500,
    this.onComplete,
  });

  final double? width;
  final double? height;

  /// Valeur actuelle de la progression.
  /// Exemple : 0, 25, 50, 75, 100
  final double progress;

  /// Valeur maximale.
  /// Par défaut : 100
  final double maxProgress;

  /// Couleur de l'arrière-plan
  final Color? backgroundColor;

  /// Couleur de la progression
  final Color? progressColor;

  /// Rayon des coins
  final double borderRadius;

  /// Durée de l'animation en millisecondes
  final int animationDuration;

  /// Action exécutée lorsque la progression atteint le maximum
  final Future Function()? onComplete;

  @override
  State<ProgressBarWithAction> createState() => _ProgressBarWithActionState();
}

class _ProgressBarWithActionState extends State<ProgressBarWithAction> {
  late double _displayProgress;

  bool _completed = false;

  @override
  void initState() {
    super.initState();

    _displayProgress = _normalizedProgress(widget.progress);

    _checkCompletion(widget.progress);
  }

  @override
  void didUpdateWidget(
    covariant ProgressBarWithAction oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);

    // La valeur envoyée par FlutterFlow a changé.
    if (oldWidget.progress != widget.progress ||
        oldWidget.maxProgress != widget.maxProgress) {
      final newProgress = _normalizedProgress(widget.progress);

      setState(() {
        _displayProgress = newProgress;
      });

      _checkCompletion(widget.progress);
    }
  }

  double _normalizedProgress(double value) {
    if (widget.maxProgress <= 0) {
      return 0.0;
    }

    final result = value / widget.maxProgress;

    if (result < 0) {
      return 0.0;
    }

    if (result > 1) {
      return 1.0;
    }

    return result;
  }

  void _checkCompletion(double value) {
    if (value >= widget.maxProgress && !_completed) {
      _completed = true;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        widget.onComplete?.call();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width ?? 300,
      height: widget.height ?? 12,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(widget.borderRadius),
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(
            begin: 0,
            end: _displayProgress,
          ),
          duration: Duration(
            milliseconds: widget.animationDuration,
          ),
          curve: Curves.easeOut,
          builder: (
            context,
            value,
            child,
          ) {
            return LinearProgressIndicator(
              value: value,
              minHeight: widget.height ?? 12,
              backgroundColor: widget.backgroundColor ?? Colors.grey.shade300,
              valueColor: AlwaysStoppedAnimation<Color>(
                widget.progressColor ?? FlutterFlowTheme.of(context).primary,
              ),
            );
          },
        ),
      ),
    );
  }
}
// Set your widget name, define your parameter, and then add the
// boilerplate code using the `</>` button on the right!
