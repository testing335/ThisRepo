import 'package:flutter/material.dart';

/// Park N' Charge Design System matching the Lahore Pilot UI specifications:
/// - Signature Electric Emerald Green (#1AD766) with deep obsidian ink (#051A0D)
/// - Crisp Light Mode (#F4F7F5 canvas, #FFFFFF elevated cards, #0D8A43 accessible green ink)
/// - Obsidian Emerald Dark Mode (#060D0A canvas, #0E1713 cards, #1FE06E bright emerald accents)
/// - Royal Parking Blue (#2563EB / #6495FF) & Lime EV Spark (#B8F84D)
abstract final class PncPalette {
  // Brand Emerald & Spark
  static const emerald = Color(0xFF1AD766);
  static const emeraldBright = Color(0xFF1FE06E);
  static const emeraldDeep = Color(0xFF0A853E);
  static const emeraldOnBright = Color(0xFF051A0D);
  static const emeraldSoftLight = Color(0xFFE6FAEE);
  static const emeraldSoftDark = Color(0xFF0C2618);
  static const emeraldBorderLight = Color(0xFF9DEAB9);
  static const emeraldBorderDark = Color(0xFF1A4B2E);

  // Parking Blue & EV Lime (Service Selection cards & badges)
  static const parkingBlue = Color(0xFF2563EB);
  static const parkingBlueLight = Color(0xFF6495FF);
  static const parkingBlueCardTop = Color(0xFF1B2B65);
  static const parkingBlueCardBottom = Color(0xFF121C47);
  static const parkingSoftLight = Color(0xFFEAF2FF);
  static const parkingSoftDark = Color(0xFF10224A);
  static const parkingInkLight = Color(0xFF1D4ED8);

  static const chargingLime = Color(0xFFB8F84D);
  static const chargingCardTop = Color(0xFF0B3D24);
  static const chargingCardBottom = Color(0xFF082719);

  // Compatibility brand tokens
  static const forestTeal = emeraldDeep;
  static const forestTealPressed = Color(0xFF076B31);
  static const drawerTeal = Color(0xFF08140F);
  static const tealTint = emeraldSoftLight;
  static const tealOnTint = Color(0xFF086930);

  static const lime = emerald;
  static const limeSoft = emeraldSoftLight;
  static const limeInk = emeraldOnBright;
  static const limeBadgeInk = emeraldDeep;

  // Status colors
  static const amberSoft = Color(0xFFFFF8E6);
  static const amberInk = Color(0xFF9A5B04);
  static const darkAmberSoft = Color(0xFF241B0B);
  static const darkAmberInk = Color(0xFFF5B841);
  static const darkAmberBorder = Color(0xFF5A4216);

  static const redSoft = Color(0xFFFEF2F2);
  static const redBorder = Color(0xFFFECACA);
  static const redInk = Color(0xFFB91C1C);
  static const darkRedSoft = Color(0xFF261214);
  static const darkRedBorder = Color(0xFF5C2428);
  static const darkRedInk = Color(0xFFFF857A);
  static const coralLogout = Color(0xFFE5484D);
  static const mapBlueDot = Color(0xFF2563EB);

  // Light surfaces & ink
  static const canvas = Color(0xFFF4F7F5);
  static const surface = Color(0xFFFFFFFF);
  static const fill = Color(0xFFEEF3F0);
  static const segmentTrack = Color(0xFFE6ECE9);
  static const hairline = Color(0xFFE0E7E3);
  static const ink = Color(0xFF0D1713);
  static const mutedInk = Color(0xFF5E6E67);

  // Dark surfaces & ink
  static const darkCanvas = Color(0xFF060D0A);
  static const darkNavyCanvas = Color(0xFF070B16);
  static const darkSurface = Color(0xFF0E1713);
  static const darkSurfaceElevated = Color(0xFF14211B);
  static const darkFill = Color(0xFF111D17);
  static const darkTrack = Color(0xFF111B16);
  static const darkHairline = Color(0xFF1E3027);
  static const darkTeal = emeraldBright;
  static const darkDeepTeal = Color(0xFF0B2E1B);
  static const darkTealTint = emeraldSoftDark;
  static const darkTealOnTint = Color(0xFF8EF3B4);
  static const darkInk = Color(0xFFF2F8F4);
  static const darkMuted = Color(0xFF8CA196);
  static const darkLime = emeraldBright;
  static const darkLimeInk = emeraldOnBright;
  static const darkLimeSoft = emeraldSoftDark;
  static const darkLimeOnSoft = Color(0xFF8EF3B4);

  // Compatibility aliases
  static const teal = emeraldDeep;
  static const electric = emeraldBright;
  static const groupedBackground = canvas;
  static const darkBackground = darkCanvas;
  static const systemBlue = parkingBlue;
  static const systemGreen = emerald;
  static const systemOrange = darkAmberInk;
  static const systemRed = coralLogout;
  static const systemIndigo = Color(0xFF6366F1);
  static const systemGray = darkMuted;
}

abstract final class PncRadius {
  static const double row = 18;
  static const double control = 14;
  static const double button = 16;
  static const double pill = 28;
  static const double tile = 12;
  static const double sheet = 26;
}

@immutable
class PncAccentTheme extends ThemeExtension<PncAccentTheme> {
  final Color lime;
  final Color onLime;
  final Color limeContainer;
  final Color groupedSurface;
  final Color controlTrack;
  final Color hairline;

  const PncAccentTheme({
    required this.lime,
    required this.onLime,
    required this.limeContainer,
    required this.groupedSurface,
    required this.controlTrack,
    required this.hairline,
  });

  static PncAccentTheme of(BuildContext context) =>
      Theme.of(context).extension<PncAccentTheme>() ??
      const PncAccentTheme(
        lime: PncPalette.emeraldBright,
        onLime: PncPalette.emeraldOnBright,
        limeContainer: PncPalette.emeraldSoftDark,
        groupedSurface: PncPalette.darkFill,
        controlTrack: PncPalette.darkTrack,
        hairline: PncPalette.darkHairline,
      );

  @override
  PncAccentTheme copyWith({
    Color? lime,
    Color? onLime,
    Color? limeContainer,
    Color? groupedSurface,
    Color? controlTrack,
    Color? hairline,
  }) => PncAccentTheme(
    lime: lime ?? this.lime,
    onLime: onLime ?? this.onLime,
    limeContainer: limeContainer ?? this.limeContainer,
    groupedSurface: groupedSurface ?? this.groupedSurface,
    controlTrack: controlTrack ?? this.controlTrack,
    hairline: hairline ?? this.hairline,
  );

  @override
  PncAccentTheme lerp(covariant ThemeExtension<PncAccentTheme>? other, double t) {
    if (other is! PncAccentTheme) return this;
    return PncAccentTheme(
      lime: Color.lerp(lime, other.lime, t) ?? lime,
      onLime: Color.lerp(onLime, other.onLime, t) ?? onLime,
      limeContainer:
          Color.lerp(limeContainer, other.limeContainer, t) ?? limeContainer,
      groupedSurface:
          Color.lerp(groupedSurface, other.groupedSurface, t) ?? groupedSurface,
      controlTrack:
          Color.lerp(controlTrack, other.controlTrack, t) ?? controlTrack,
      hairline: Color.lerp(hairline, other.hairline, t) ?? hairline,
    );
  }
}

ThemeData appTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final primary = dark ? PncPalette.emeraldBright : PncPalette.emeraldDeep;
  final ctaFill = dark ? PncPalette.emeraldBright : PncPalette.emerald;
  final background = dark ? PncPalette.darkCanvas : PncPalette.canvas;
  final surface = dark ? PncPalette.darkSurface : PncPalette.surface;
  final hairline = dark ? PncPalette.darkHairline : PncPalette.hairline;
  final fill = dark ? PncPalette.darkFill : PncPalette.fill;
  final track = dark ? PncPalette.darkTrack : PncPalette.segmentTrack;
  final label = dark ? PncPalette.darkInk : PncPalette.ink;
  final secondaryLabel = dark ? PncPalette.darkMuted : PncPalette.mutedInk;

  final colors = ColorScheme.fromSeed(
    seedColor: PncPalette.emerald,
    brightness: brightness,
  ).copyWith(
    primary: primary,
    onPrimary: dark ? PncPalette.emeraldOnBright : const Color(0xFFFFFFFF),
    primaryContainer:
        dark ? PncPalette.emeraldSoftDark : PncPalette.emeraldSoftLight,
    onPrimaryContainer:
        dark ? PncPalette.darkTealOnTint : PncPalette.tealOnTint,
    secondary: dark ? PncPalette.emeraldBright : PncPalette.parkingBlue,
    onSecondary: dark ? PncPalette.emeraldOnBright : const Color(0xFFFFFFFF),
    secondaryContainer:
        dark ? PncPalette.parkingSoftDark : PncPalette.parkingSoftLight,
    onSecondaryContainer:
        dark ? const Color(0xFF93C5FD) : PncPalette.parkingInkLight,
    tertiary: ctaFill,
    onTertiary: PncPalette.emeraldOnBright,
    surface: surface,
    surfaceContainerLowest: surface,
    surfaceContainerLow: surface,
    surfaceContainer: surface,
    surfaceContainerHigh: fill,
    surfaceContainerHighest: fill,
    onSurface: label,
    onSurfaceVariant: secondaryLabel,
    outline: secondaryLabel,
    outlineVariant: hairline,
    error: dark ? PncPalette.darkRedInk : PncPalette.redInk,
    onError: dark ? const Color(0xFF3B0504) : const Color(0xFFFFFFFF),
    errorContainer: dark ? PncPalette.darkRedSoft : PncPalette.redSoft,
    onErrorContainer: dark ? const Color(0xFFFFD0CC) : PncPalette.redInk,
    surfaceTint: Colors.transparent,
  );

  final base = ThemeData(
    useMaterial3: true,
    platform: TargetPlatform.iOS,
    colorScheme: colors,
    fontFamily: 'Inter',
    extensions: [
      PncAccentTheme(
        lime: ctaFill,
        onLime: PncPalette.emeraldOnBright,
        limeContainer:
            dark ? PncPalette.emeraldSoftDark : PncPalette.emeraldSoftLight,
        groupedSurface: fill,
        controlTrack: track,
        hairline: hairline,
      ),
    ],
  );
  final text = base.textTheme.apply(
    bodyColor: label,
    displayColor: label,
  );

  final cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(PncRadius.row),
    side: BorderSide(color: hairline, width: 1),
  );
  final pillShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(PncRadius.button),
  );
  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(PncRadius.control),
    borderSide: BorderSide(color: hairline, width: 1),
  );

  return base.copyWith(
    scaffoldBackgroundColor: background,
    canvasColor: background,
    splashColor: ctaFill.withValues(alpha: 0.1),
    highlightColor: ctaFill.withValues(alpha: 0.06),
    textTheme: text.copyWith(
      displaySmall: text.displaySmall?.copyWith(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.9,
        height: 1.14,
      ),
      headlineMedium: text.headlineMedium?.copyWith(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.7,
        height: 1.16,
      ),
      headlineSmall: text.headlineSmall?.copyWith(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.45,
        height: 1.2,
      ),
      titleLarge: text.titleLarge?.copyWith(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
      ),
      titleMedium: text.titleMedium?.copyWith(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.25,
      ),
      titleSmall: text.titleSmall?.copyWith(
        fontSize: 14.5,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.15,
      ),
      bodyLarge: text.bodyLarge?.copyWith(
        fontSize: 15.5,
        letterSpacing: -0.2,
        height: 1.38,
      ),
      bodyMedium: text.bodyMedium?.copyWith(
        fontSize: 14,
        letterSpacing: -0.1,
        height: 1.4,
      ),
      bodySmall: text.bodySmall?.copyWith(
        fontSize: 12.5,
        color: secondaryLabel,
        height: 1.35,
      ),
      labelLarge: text.labelLarge?.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.15,
      ),
      labelMedium: text.labelMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      labelSmall: text.labelSmall?.copyWith(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: secondaryLabel,
      ),
    ),
    visualDensity: VisualDensity.standard,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: label,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleLarge?.copyWith(
        color: label,
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.35,
      ),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black.withValues(alpha: dark ? 0.35 : 0.04),
      elevation: dark ? 0 : 0.5,
      margin: EdgeInsets.zero,
      shape: cardShape,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(PncRadius.sheet),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: hairline),
      ),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: dark ? PncPalette.darkSurface : PncPalette.canvas,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: const RoundedRectangleBorder(),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: fill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
      hintStyle: text.bodyMedium?.copyWith(color: secondaryLabel),
      labelStyle: text.bodyMedium?.copyWith(color: secondaryLabel),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PncRadius.control),
        borderSide: BorderSide(color: ctaFill, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PncRadius.control),
        borderSide: BorderSide(color: colors.error, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(PncRadius.control),
        borderSide: BorderSide(color: colors.error, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 52),
        elevation: 0,
        backgroundColor: ctaFill,
        foregroundColor: PncPalette.emeraldOnBright,
        disabledBackgroundColor: track,
        disabledForegroundColor: secondaryLabel,
        textStyle: text.labelLarge?.copyWith(
          fontSize: 15.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.15,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        shape: pillShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 50),
        foregroundColor: label,
        backgroundColor: dark ? PncPalette.darkSurfaceElevated : surface,
        side: BorderSide(color: hairline, width: 1.2),
        textStyle: text.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.15,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        shape: pillShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 44),
        foregroundColor: primary,
        textStyle: text.labelLarge?.copyWith(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? PncPalette.darkNavyCanvas : surface,
      indicatorColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 24,
          color: s.contains(WidgetState.selected)
              ? (dark ? PncPalette.chargingLime : PncPalette.emeraldDeep)
              : secondaryLabel,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelSmall?.copyWith(
          fontSize: 11.5,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: s.contains(WidgetState.selected)
              ? (dark ? PncPalette.chargingLime : PncPalette.emeraldDeep)
              : secondaryLabel,
        ),
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      iconColor: primary,
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodySmall,
    ),
    chipTheme: base.chipTheme.copyWith(
      side: BorderSide(color: hairline),
      backgroundColor: surface,
      selectedColor: dark ? PncPalette.emeraldBright : PncPalette.ink,
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    ),
    dividerTheme: DividerThemeData(color: hairline, space: 1, thickness: 0.75),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: PncPalette.darkSurfaceElevated,
      contentTextStyle: text.bodyMedium?.copyWith(color: PncPalette.darkInk),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: PncPalette.darkHairline),
      ),
    ),
  );
}
