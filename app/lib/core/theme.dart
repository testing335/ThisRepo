import 'package:flutter/material.dart';

/// Park N Charge Palette:
/// Light mode: Crisp Blue & White (#FFFFFF, #F4F8FD, Royal Blue #0B5ED7).
/// Dark mode: Sleek Black & Blue (#05080F, #0B1220, Electric Blue #4DA3FF,
/// Sky Cyan CTA #38BDF8).
abstract final class PncPalette {
  // Brand — Light (Blue & White)
  static const forestTeal = Color(0xFF0B5ED7);
  static const forestTealPressed = Color(0xFF084298);
  static const drawerTeal = Color(0xFF08142C);
  static const tealTint = Color(0xFFE3EEFF);
  static const tealOnTint = Color(0xFF073B8C);

  static const lime = Color(0xFF1A73E8);
  static const limeSoft = Color(0xFFDFECFF);
  static const limeInk = Color(0xFFFFFFFF);
  static const limeBadgeInk = Color(0xFF0B4DB8);

  // Status
  static const amberSoft = Color(0xFFFFF4E0);
  static const amberInk = Color(0xFF8A510A);
  static const darkAmberSoft = Color(0xFF281D0D);
  static const darkAmberInk = Color(0xFFF7BA52);
  static const coralLogout = Color(0xFFFF7A6B);
  static const mapBlueDot = Color(0xFF2563EB);

  // Light surfaces & ink (Blue & White)
  static const canvas = Color(0xFFF4F8FD);
  static const surface = Color(0xFFFFFFFF);
  static const fill = Color(0xFFEAF1FB);
  static const segmentTrack = Color(0xFFE1EBF8);
  static const hairline = Color(0xFFD4E1F2);
  static const ink = Color(0xFF0B1629);
  static const mutedInk = Color(0xFF4B5E7A);

  // Dark surfaces & ink (Black & Blue)
  static const darkCanvas = Color(0xFF05080F);
  static const darkSurface = Color(0xFF0B1220);
  static const darkSurfaceElevated = Color(0xFF101A2E);
  static const darkFill = Color(0xFF111D33);
  static const darkTrack = Color(0xFF101B30);
  static const darkHairline = Color(0xFF1E2F4D);
  static const darkTeal = Color(0xFF4DA3FF);
  static const darkDeepTeal = Color(0xFF0F3B7A);
  static const darkTealTint = Color(0xFF0F2747);
  static const darkTealOnTint = Color(0xFFCFE5FF);
  static const darkInk = Color(0xFFF2F6FC);
  static const darkMuted = Color(0xFF93A8C7);
  static const darkLime = Color(0xFF38BDF8);
  static const darkLimeInk = Color(0xFF041526);
  static const darkLimeSoft = Color(0xFF0E2944);
  static const darkLimeOnSoft = Color(0xFFBAE6FD);

  // Compatibility aliases
  static const teal = forestTeal;
  static const electric = darkLime;
  static const groupedBackground = canvas;
  static const darkBackground = darkCanvas;
  static const systemBlue = mapBlueDot;
  static const systemGreen = Color(0xFF38BDF8);
  static const systemOrange = darkAmberInk;
  static const systemRed = coralLogout;
  static const systemIndigo = Color(0xFF6366F1);
  static const systemGray = darkMuted;
}

abstract final class PncRadius {
  static const double row = 16;
  static const double control = 12;
  static const double button = 28;
  static const double tile = 10;
  static const double sheet = 24;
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
        lime: PncPalette.darkLime,
        onLime: PncPalette.limeInk,
        limeContainer: PncPalette.darkLimeSoft,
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
  final primary = dark ? PncPalette.darkTeal : PncPalette.forestTeal;
  final background = dark ? PncPalette.darkCanvas : PncPalette.canvas;
  final surface = dark ? PncPalette.darkSurface : PncPalette.surface;
  final hairline = dark ? PncPalette.darkHairline : PncPalette.hairline;
  final fill = dark ? PncPalette.darkFill : PncPalette.fill;
  final track = dark ? PncPalette.darkTrack : PncPalette.segmentTrack;
  final label = dark ? PncPalette.darkInk : PncPalette.ink;
  final secondaryLabel = dark ? PncPalette.darkMuted : PncPalette.mutedInk;

  final colors = ColorScheme.fromSeed(
    seedColor: PncPalette.forestTeal,
    brightness: brightness,
  ).copyWith(
    primary: primary,
    onPrimary: dark ? PncPalette.darkLimeInk : const Color(0xFFFFFFFF),
    primaryContainer: dark ? PncPalette.darkTealTint : PncPalette.tealTint,
    onPrimaryContainer:
        dark ? PncPalette.darkTealOnTint : PncPalette.tealOnTint,
    secondary: dark ? PncPalette.darkLime : PncPalette.limeBadgeInk,
    onSecondary: dark ? PncPalette.darkLimeInk : const Color(0xFFFFFFFF),
    secondaryContainer: dark ? PncPalette.darkLimeSoft : PncPalette.limeSoft,
    onSecondaryContainer:
        dark ? PncPalette.darkLimeOnSoft : PncPalette.tealOnTint,
    tertiary: dark ? PncPalette.darkLime : PncPalette.lime,
    onTertiary: dark ? PncPalette.darkLimeInk : PncPalette.limeInk,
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
    error: dark ? const Color(0xFFFF8F85) : const Color(0xFFC52C26),
    onError: dark ? const Color(0xFF3B0504) : const Color(0xFFFFFFFF),
    errorContainer: dark ? const Color(0xFF3E1818) : const Color(0xFFFFECEA),
    onErrorContainer: dark ? const Color(0xFFFFD8D4) : const Color(0xFF831814),
    surfaceTint: Colors.transparent,
  );

  final base = ThemeData(
    useMaterial3: true,
    platform: TargetPlatform.iOS,
    colorScheme: colors,
    fontFamily: 'Inter',
    extensions: [
      PncAccentTheme(
        lime: dark ? PncPalette.darkLime : PncPalette.lime,
        onLime: dark ? PncPalette.darkLimeInk : PncPalette.limeInk,
        limeContainer: dark ? PncPalette.darkLimeSoft : PncPalette.limeSoft,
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
    side: dark ? BorderSide(color: hairline, width: 1) : BorderSide.none,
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
    splashColor: primary.withValues(alpha: 0.08),
    highlightColor: primary.withValues(alpha: 0.05),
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
        fontWeight: FontWeight.w600,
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
      centerTitle: true,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleMedium?.copyWith(
        color: label,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
    ),
    cardTheme: CardThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black.withValues(alpha: dark ? 0.35 : 0.06),
      elevation: dark ? 0 : 1,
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
        side: dark ? BorderSide(color: hairline) : BorderSide.none,
      ),
    ),
    drawerTheme: const DrawerThemeData(
      backgroundColor: PncPalette.drawerTeal,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(),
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
        borderSide: BorderSide(color: primary, width: 1.5),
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
        backgroundColor: primary,
        foregroundColor: colors.onPrimary,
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
        side: BorderSide(color: hairline, width: 1.1),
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
      backgroundColor: surface,
      indicatorColor: colors.primaryContainer,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 24,
          color: s.contains(WidgetState.selected) ? primary : secondaryLabel,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => text.labelSmall?.copyWith(
          fontSize: 11.5,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? primary : secondaryLabel,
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
      backgroundColor: fill,
      selectedColor: colors.primaryContainer,
      showCheckmark: false,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
