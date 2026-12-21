import 'dart:ui';

import 'package:flutter/material.dart';

class GlassTokens {
  static const double radiusSmall = 14;
  static const double radiusMedium = 20;
  static const double radiusLarge = 26;
  static const double radiusPill = 999;

  static const double blurLight = 10;
  static const double blurMedium = 14;
  static const double blurHeavy = 18;

  static const Color accentTeal = Color(0xFF167C68);
  static const Color accentSoft = Color(0xFF3FA690);
  static const Color accentGold = Color(0xFFC89B3C);

  static ThemeData lightTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accentTeal,
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      cardTheme: const CardThemeData(
        color: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: Colors.white.withValues(alpha: 0.78),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLarge),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.65)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.45),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.6)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: const BorderSide(color: accentTeal, width: 1.4),
        ),
      ),
    );
  }

  static ThemeData darkTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: accentTeal,
      brightness: Brightness.dark,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      cardTheme: const CardThemeData(
        color: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: const Color(0xFF121A1D).withValues(alpha: 0.82),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusLarge),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.07),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSmall),
          borderSide: const BorderSide(color: accentSoft, width: 1.4),
        ),
      ),
    );
  }
}

class GlassBackground extends StatelessWidget {
  const GlassBackground({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? const [
                        Color(0xFF0A1114),
                        Color(0xFF0F1B1E),
                        Color(0xFF131B24),
                      ]
                    : const [
                        Color(0xFFE9F2F0),
                        Color(0xFFF3F6F8),
                        Color(0xFFE6EEF4),
                      ],
              ),
            ),
          ),
        ),
        Positioned(
          top: -90,
          left: -70,
          child: _AmbientOrb(
            size: 260,
            color: isDark
                ? const Color(0xFF167C68).withValues(alpha: 0.22)
                : const Color(0xFF6CC7B3).withValues(alpha: 0.28),
          ),
        ),
        Positioned(
          top: 180,
          right: -80,
          child: _AmbientOrb(
            size: 240,
            color: isDark
                ? const Color(0xFF28587B).withValues(alpha: 0.20)
                : const Color(0xFF9AC2E4).withValues(alpha: 0.26),
          ),
        ),
        Positioned(
          bottom: -100,
          left: 40,
          child: _AmbientOrb(
            size: 280,
            color: isDark
                ? const Color(0xFFC89B3C).withValues(alpha: 0.10)
                : const Color(0xFFE3C88E).withValues(alpha: 0.22),
          ),
        ),
        child,
      ],
    );
  }
}

class _AmbientOrb extends StatelessWidget {
  const _AmbientOrb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    ),
  );
}

class GlassSurface extends StatelessWidget {
  const GlassSurface({
    required this.child,
    this.borderRadius = GlassTokens.radiusMedium,
    this.blur = GlassTokens.blurMedium,
    this.useBlur = false,
    this.padding,
    this.margin,
    this.opacity,
    this.borderColor,
    super.key,
  });

  final Widget child;
  final double borderRadius;
  final double blur;
  final bool useBlur;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? opacity;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final baseAlpha = opacity ?? (isDark ? 0.12 : 0.58);
    final topColor = isDark
        ? Colors.white.withValues(alpha: baseAlpha + 0.04)
        : Colors.white.withValues(alpha: (baseAlpha + 0.14).clamp(0.0, 0.92));
    final bottomColor = isDark
        ? Colors.white.withValues(alpha: (baseAlpha - 0.04).clamp(0.02, 1.0))
        : Colors.white.withValues(alpha: baseAlpha);
    final stroke =
        borderColor ??
        (isDark
            ? Colors.white.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.72));

    return RepaintBoundary(
      child: Container(
        margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: useBlur
            ? BackdropFilter(
                filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
                child: _buildInner(
                  borderRadius,
                  topColor,
                  bottomColor,
                  stroke,
                ),
              )
            : _buildInner(borderRadius, topColor, bottomColor, stroke),
      ),
    ),
    );
  }

  Widget _buildInner(
    double borderRadius,
    Color topColor,
    Color bottomColor,
    Color stroke,
  ) => Container(
    padding: padding,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(borderRadius),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [topColor, bottomColor],
      ),
      border: Border.all(color: stroke, width: 1),
    ),
    child: child,
  );
}

class GlassModalSheet extends StatelessWidget {
  const GlassModalSheet({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(
        top: Radius.circular(GlassTokens.radiusLarge),
      ),
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: GlassTokens.blurHeavy,
          sigmaY: GlassTokens.blurHeavy,
        ),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(GlassTokens.radiusLarge),
            ),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      const Color(0xFF162024).withValues(alpha: 0.88),
                      const Color(0xFF0E1518).withValues(alpha: 0.94),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.84),
                      const Color(0xFFF3F7F6).withValues(alpha: 0.92),
                    ],
            ),
            border: Border(
              top: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
