import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Centralized design tokens and theme configuration for Stokly.
class StoklyTheme {
  static const forest = Color(0xFF103B34);
  static const forestLight = Color(0xFF1A5C4E);
  static const emerald = Color(0xFF0E7C66);
  static const mint = Color(0xFFD9F3E1);
  static const mintAccent = Color(0xFF9AE8BA);

  static const background = Color(0xFFF4F7F4);
  static const surface = Colors.white;
  static const surfaceAlt = Color(0xFFF6F9F6);
  static const border = Color(0xFFE1E8E1);
  static const borderStrong = Color(0xFFCDE0D3);

  static const ink = Color(0xFF142620);
  static const muted = Color(0xFF5A6E66);

  // Semantic category colors
  static const capitalColor = Color(0xFF3B5BDB);
  static const capitalBg = Color(0xFFEDF2FF);

  static const incomeColor = Color(0xFF0E9F6E);
  static const incomeBg = Color(0xFFE6F7F0);

  static const expenseColor = Color(0xFFE04F5F);
  static const expenseBg = Color(0xFFFDF0F2);

  static const warningColor = Color(0xFFD97706);
  static const warningBg = Color(0xFFFEF3C7);

  static const stockColor = Color(0xFF0E7C66);
  static const stockBg = Color(0xFFE8F5F1);

  static const radiusSm = 12.0;
  static const radiusMd = 16.0;
  static const radiusLg = 22.0;
  static const radiusXl = 26.0;
  static const addIconSize = 20.0;

  static const pagePadding = EdgeInsets.symmetric(horizontal: 16);

  static const formDialogConstraints = BoxConstraints(
    minWidth: 340,
    maxWidth: 560,
  );
  static const formDialogInset = EdgeInsets.symmetric(
    horizontal: 12,
    vertical: 20,
  );
  static const formDialogContent = EdgeInsets.fromLTRB(18, 14, 18, 20);

  static ThemeData light() {
    final base = ColorScheme.fromSeed(
      seedColor: forest,
      primary: forest,
      secondary: emerald,
      surface: surface,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: base.copyWith(
        surface: surface,
        surfaceContainerHighest: surfaceAlt,
        outlineVariant: border,
      ),
      scaffoldBackgroundColor: background,
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        titleTextStyle: TextStyle(
          color: ink,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusMd),
          side: const BorderSide(color: border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusXl),
        ),
        titleTextStyle: const TextStyle(
          color: ink,
          fontSize: 19,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.3,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: forest,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: muted,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: forest,
        foregroundColor: Colors.white,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: inputTheme(),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: ink,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        elevation: 0,
        height: 66,
        indicatorColor: stockBg,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: forest, size: 22);
          }
          return const IconThemeData(color: muted, size: 21);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              color: forest,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            );
          }
          return const TextStyle(
            color: muted,
            fontSize: 11,
            fontWeight: FontWeight.w500,
          );
        }),
      ),
    );
  }

  static InputDecorationTheme inputTheme() {
    final radius = BorderRadius.circular(14);
    return InputDecorationTheme(
      filled: true,
      fillColor: surfaceAlt,
      hintStyle: const TextStyle(color: muted),
      labelStyle: const TextStyle(color: muted, fontWeight: FontWeight.w500),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: forest, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: expenseColor),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: const BorderSide(color: expenseColor, width: 1.6),
      ),
      errorMaxLines: 2,
    );
  }

  static InputDecoration fieldDecoration({
    String? label,
    String? hint,
    IconData? icon,
    String? prefixText,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      prefixIcon: icon == null ? null : Icon(icon, size: 20, color: forest),
    );
  }
}

/// Reusable hero gradient card with subtle decorative rings.
class StoklyHeroCard extends StatelessWidget {
  const StoklyHeroCard({
    super.key,
    required this.child,
    this.colors = const [StoklyTheme.forest, StoklyTheme.forestLight],
    this.ringColor = const Color(0x269AE8BA),
    this.padding = const EdgeInsets.all(22),
  });

  final Widget child;
  final List<Color> colors;
  final Color ringColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
        borderRadius: BorderRadius.circular(StoklyTheme.radiusXl),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.2),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            end: -36,
            top: -36,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: ringColor, width: 22),
                ),
                child: const SizedBox.square(dimension: 156),
              ),
            ),
          ),
          PositionedDirectional(
            start: -28,
            bottom: -44,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: ringColor.withValues(alpha: 0.12),
                ),
                child: const SizedBox.square(dimension: 112),
              ),
            ),
          ),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

/// Small tinted icon container used in cards, list items, and dialog headers.
class StoklyIconBadge extends StatelessWidget {
  const StoklyIconBadge({
    super.key,
    required this.icon,
    required this.color,
    required this.background,
    this.size = 42,
    this.iconSize = 20,
    this.radius = 13,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final double size;
  final double iconSize;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, color: color, size: iconSize),
    );
  }
}
