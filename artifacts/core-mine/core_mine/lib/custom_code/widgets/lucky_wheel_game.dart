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

import 'dart:math' as math;
import 'dart:ui' as ui;

class LuckyWheelGame extends StatefulWidget {
  const LuckyWheelGame({
    super.key,
    this.width,
    this.height,
    required this.currentPoints,
    this.spinCost = 1,
    this.spinDurationSeconds = 4,
    this.onSpinRequest,
    this.onSpinComplete,
  });

  final double? width;
  final double? height;

  /// Nombre de points disponibles avant le lancement.
  final int currentPoints;

  /// Coût d'un tour.
  final int spinCost;

  /// Durée de l'animation en secondes.
  final int spinDurationSeconds;

  /// Demande au serveur le résultat du tour avant l'animation.
  final Future<int> Function()? onSpinRequest;

  /// Action FlutterFlow appelée à la fin du tour.
  /// Le gain est transmis sous forme d'Integer.
  final Future Function(int reward)? onSpinComplete;

  @override
  State<LuckyWheelGame> createState() => _LuckyWheelGameState();
}

class _LuckyWheelGameState extends State<LuckyWheelGame>
    with SingleTickerProviderStateMixin {
  // ============================================================
  // RÉCOMPENSES
  // ============================================================

  static const List<int> _rewards = [
    20000,
    500,
    12000,
    2500,
    1500,
    800,
    4000,
    75000,
  ];

  // Pourcentages de probabilité.
  // Total = 100 %
  static const List<int> _rewardPercentages = [
    0,
    35,
    0,
    10,
    20,
    30,
    5,
    0,
  ];

  // ============================================================
  // ANIMATION
  // ============================================================

  late AnimationController _controller;
  Animation<double>? _rotationAnimation;

  double _currentAngle = 0.0;

  bool _isSpinning = false;

  int? _selectedRewardIndex;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: Duration(
        seconds: math.max(1, widget.spinDurationSeconds),
      ),
    );

    _controller.addListener(() {
      if (_rotationAnimation != null) {
        setState(() {
          _currentAngle = _rotationAnimation!.value;
        });
      }
    });

    _controller.addStatusListener((status) async {
      if (status == AnimationStatus.completed) {
        final int? rewardIndex = _selectedRewardIndex;

        setState(() {
          _isSpinning = false;
        });

        if (rewardIndex != null &&
            rewardIndex >= 0 &&
            rewardIndex < _rewards.length) {
          final int reward = _rewards[rewardIndex];

          // Envoie le gain à FlutterFlow.
          if (widget.onSpinComplete != null) {
            await widget.onSpinComplete!(reward);
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // ============================================================
  // SÉLECTION ALÉATOIRE PONDÉRÉE
  // ============================================================

  int _selectRewardIndex() {
    int totalPercentage = 0;

    for (final percentage in _rewardPercentages) {
      if (percentage > 0) {
        totalPercentage += percentage;
      }
    }

    if (totalPercentage <= 0) {
      return 1;
    }

    final int randomValue = math.Random().nextInt(totalPercentage) + 1;

    int accumulated = 0;

    for (int i = 0; i < _rewardPercentages.length; i++) {
      final int percentage = _rewardPercentages[i];

      if (percentage <= 0) {
        continue;
      }

      accumulated += percentage;

      if (randomValue <= accumulated) {
        return i;
      }
    }

    return 1;
  }

  // ============================================================
  // LANCEMENT DE LA ROUE
  // ============================================================

  Future<void> _spin() async {
    if (_isSpinning) {
      return;
    }

    // Pas assez de points = aucun lancement.
    if (widget.currentPoints < widget.spinCost) {
      return;
    }

    setState(() {
      _isSpinning = true;
    });

    late final int rewardIndex;
    try {
      final reward = widget.onSpinRequest != null
          ? await widget.onSpinRequest!()
          : _rewards[_selectRewardIndex()];
      rewardIndex = _rewards.indexOf(reward);
      if (rewardIndex < 0) {
        throw StateError('Le serveur a retourné une récompense inconnue.');
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSpinning = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Impossible de lancer la roue. Réessaie.'),
          ),
        );
      }
      return;
    }

    _selectedRewardIndex = rewardIndex;

    const int numberOfFullRotations = 6;

    final double sectorAngle = (2 * math.pi) / _rewards.length;

    // Chaque secteur doit être centré sur le haut de la roue.
    final double targetAngle = _currentAngle +
        (numberOfFullRotations * 2 * math.pi) -
        (rewardIndex * sectorAngle);

    final double startAngle = _currentAngle;

    _rotationAnimation = Tween<double>(
      begin: startAngle,
      end: targetAngle,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
      ),
    );

    _controller
      ..reset()
      ..forward();
  }

  // ============================================================
  // CONSTRUCTION
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final double availableWidth = widget.width ?? 320.0;
    final double availableHeight = widget.height ?? 370.0;

    final double wheelSize = math.min(
      availableWidth,
      math.min(
        availableHeight - 20.0,
        320.0,
      ),
    );

    final double safeWheelSize = math.max(240.0, wheelSize);

    return SizedBox(
      width: availableWidth,
      height: availableHeight,
      child: Stack(
        alignment: Alignment.topCenter,
        clipBehavior: Clip.none,
        children: [
          // ======================================================
          // ROUE
          // ======================================================

          Positioned(
            top: 18,
            child: SizedBox(
              width: safeWheelSize,
              height: safeWheelSize,
              child: CustomPaint(
                painter: _LuckyWheelPainter(
                  rotation: _currentAngle,
                  rewards: _rewards,
                ),
              ),
            ),
          ),

          // ======================================================
          // FLÈCHE / POINTEUR
          // ======================================================

          Positioned(
            top: 2,
            child: CustomPaint(
              size: const Size(42, 48),
              painter: _PointerPainter(),
            ),
          ),

          // ======================================================
          // BOUTON GO AU CENTRE
          // ======================================================

          Positioned(
            top: 18 + (safeWheelSize / 2) - 34,
            child: GestureDetector(
              onTap: _isSpinning ? null : _spin,
              child: AnimatedScale(
                scale: _isSpinning ? 0.94 : 1.0,
                duration: const Duration(milliseconds: 150),
                child: CustomPaint(
                  size: const Size(68, 68),
                  painter: _GoButtonPainter(
                    enabled:
                        !_isSpinning && widget.currentPoints >= widget.spinCost,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ==================================================================
// PEINTRE DE LA ROUE
// ==================================================================

class _LuckyWheelPainter extends CustomPainter {
  _LuckyWheelPainter({
    required this.rotation,
    required this.rewards,
  });

  final double rotation;
  final List<int> rewards;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(
      size.width / 2,
      size.height / 2,
    );

    final double radius = math.min(size.width, size.height) / 2;

    final double sectorAngle = (2 * math.pi) / rewards.length;

    // ==========================================================
    // OMBRE EXTÉRIEURE
    // ==========================================================

    final Paint shadowPaint = Paint()
      ..color = const Color(0x33000000)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(
      center.translate(0, 5),
      radius * 0.98,
      shadowPaint,
    );

    // ==========================================================
    // ROUE
    // ==========================================================

    canvas.save();

    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    canvas.translate(-center.dx, -center.dy);

    final List<Color> sectorColors = [
      const Color(0xFFFFF1C1),
      const Color(0xFFD99B35),
      const Color(0xFFFFF1C1),
      const Color(0xFFC62828),
      const Color(0xFFFFF1C1),
      const Color(0xFF2E8B57),
      const Color(0xFFFFF1C1),
      const Color(0xFFD99B35),
    ];

    // ==========================================================
    // SECTEURS
    // ==========================================================

    for (int i = 0; i < rewards.length; i++) {
      final double startAngle = -math.pi / 2 + (i * sectorAngle);

      final Paint sectorPaint = Paint()
        ..color = sectorColors[i % sectorColors.length]
        ..style = PaintingStyle.fill;

      final Rect rect = Rect.fromCircle(
        center: center,
        radius: radius * 0.91,
      );

      canvas.drawArc(
        rect,
        startAngle,
        sectorAngle,
        true,
        sectorPaint,
      );

      // Séparation entre les secteurs.
      final Paint linePaint = Paint()
        ..color = const Color(0xFF8A5A16)
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;

      final double lineX = center.dx + math.cos(startAngle) * radius * 0.91;

      final double lineY = center.dy + math.sin(startAngle) * radius * 0.91;

      canvas.drawLine(
        center,
        Offset(lineX, lineY),
        linePaint,
      );
    }

    canvas.restore();

    // ==========================================================
    // BORDURE EXTÉRIEURE
    // ==========================================================

    final Paint outerBorderPaint = Paint()
      ..color = const Color(0xFF8A5A16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7;

    canvas.drawCircle(
      center,
      radius * 0.92,
      outerBorderPaint,
    );

    // Bordure intérieure.
    final Paint innerBorderPaint = Paint()
      ..color = const Color(0xFFFFD66B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    canvas.drawCircle(
      center,
      radius * 0.85,
      innerBorderPaint,
    );

    // ==========================================================
    // TEXTES DES RÉCOMPENSES
    // ==========================================================

    canvas.save();

    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    canvas.translate(-center.dx, -center.dy);

    for (int i = 0; i < rewards.length; i++) {
      final double angle = -math.pi / 2 + (i * sectorAngle) + (sectorAngle / 2);

      final double textRadius = radius * 0.67;

      final Offset textCenter = Offset(
        center.dx + math.cos(angle) * textRadius,
        center.dy + math.sin(angle) * textRadius,
      );

      _drawRewardText(
        canvas,
        textCenter,
        rewards[i],
        angle,
      );
    }

    canvas.restore();

    // ==========================================================
    // CENTRE DE LA ROUE
    // ==========================================================

    final Paint centerOuterPaint = Paint()
      ..color = const Color(0xFF8A5A16)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(
      center,
      radius * 0.205,
      centerOuterPaint,
    );

    final Paint centerInnerPaint = Paint()
      ..color = const Color(0xFFFFD66B)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(
      center,
      radius * 0.17,
      centerInnerPaint,
    );
  }

  void _drawRewardText(
    Canvas canvas,
    Offset center,
    int reward,
    double angle,
  ) {
    final String text = _formatAmount(reward);

    final bool isDarkBackground = reward == 2500 || reward == 800;

    final Color textColor =
        isDarkBackground ? Colors.white : const Color(0xFF4B2E05);

    final TextPainter textPainter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: textColor,
          fontSize: 15,
          fontWeight: FontWeight.w900,
          shadows: const [
            Shadow(
              color: Color(0x55000000),
              blurRadius: 2,
              offset: Offset(1, 1),
            ),
          ],
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      textAlign: TextAlign.center,
    );

    textPainter.layout(
      maxWidth: 75,
    );

    canvas.save();

    canvas.translate(
      center.dx,
      center.dy,
    );

    canvas.rotate(angle + math.pi / 2);

    textPainter.paint(
      canvas,
      Offset(
        -textPainter.width / 2,
        -textPainter.height / 2,
      ),
    );

    canvas.restore();
  }

  String _formatAmount(int amount) {
    if (amount >= 1000) {
      final String value = (amount / 1000).toStringAsFixed(
        amount % 1000 == 0 ? 0 : 1,
      );

      return '${value}K';
    }

    return amount.toString();
  }

  @override
  bool shouldRepaint(
    covariant _LuckyWheelPainter oldDelegate,
  ) {
    return oldDelegate.rotation != rotation || oldDelegate.rewards != rewards;
  }
}

// ==================================================================
// POINTEUR
// ==================================================================

class _PointerPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Path path = Path();

    path.moveTo(size.width / 2, size.height);
    path.lineTo(5, 5);
    path.quadraticBezierTo(
      size.width / 2,
      -4,
      size.width - 5,
      5,
    );
    path.close();

    final Paint shadowPaint = Paint()
      ..color = const Color(0x44000000)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.translate(0, 3);
    canvas.drawPath(path, shadowPaint);
    canvas.restore();

    final Paint pointerPaint = Paint()
      ..color = const Color(0xFFC62828)
      ..style = PaintingStyle.fill;

    canvas.drawPath(
      path,
      pointerPaint,
    );

    final Paint borderPaint = Paint()
      ..color = const Color(0xFF7F1717)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawPath(
      path,
      borderPaint,
    );
  }

  @override
  bool shouldRepaint(
    covariant _PointerPainter oldDelegate,
  ) {
    return false;
  }
}

// ==================================================================
// BOUTON GO
// ==================================================================

class _GoButtonPainter extends CustomPainter {
  _GoButtonPainter({
    required this.enabled,
  });

  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = Offset(
      size.width / 2,
      size.height / 2,
    );

    final double radius = math.min(size.width, size.height) / 2;

    // Ombre.
    final Paint shadowPaint = Paint()
      ..color = const Color(0x55000000)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(
      center.translate(0, 3),
      radius * 0.95,
      shadowPaint,
    );

    // Cercle extérieur.
    final Paint outerPaint = Paint()
      ..color = enabled ? const Color(0xFF8A5A16) : const Color(0xFF777777)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(
      center,
      radius * 0.96,
      outerPaint,
    );

    // Cercle intérieur.
    final Paint innerPaint = Paint()
      ..color = enabled ? const Color(0xFFFFC83D) : const Color(0xFFAAAAAA)
      ..style = PaintingStyle.fill;

    canvas.drawCircle(
      center,
      radius * 0.80,
      innerPaint,
    );

    // Texte GO.
    final TextPainter textPainter = TextPainter(
      text: TextSpan(
        text: 'GO',
        style: TextStyle(
          color: enabled ? const Color(0xFF4B2E05) : const Color(0xFF555555),
          fontSize: 20,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: ui.TextDirection.ltr,
      textAlign: TextAlign.center,
    );

    textPainter.layout();

    textPainter.paint(
      canvas,
      Offset(
        center.dx - textPainter.width / 2,
        center.dy - textPainter.height / 2,
      ),
    );
  }

  @override
  bool shouldRepaint(
    covariant _GoButtonPainter oldDelegate,
  ) {
    return oldDelegate.enabled != enabled;
  }
}

// Set your widget name, define your parameter, and then add the
// boilerplate code using the `</>` button on the right!

// Set your widget name, define your parameter, and then add the
// boilerplate code using the `</>` button on the right!
