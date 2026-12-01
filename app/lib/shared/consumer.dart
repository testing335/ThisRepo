import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/domain.dart';
import '../core/l10n.dart';
import '../core/session.dart';
import '../core/theme.dart';

/// Formats minor PKR units cleanly as "Rs 550" (when whole) or "Rs 550.50".
String pkrShort(dynamic minor) {
  final n = whole(minor);
  final major = n ~/ 100;
  final rem = (n % 100).abs();
  final formatted = _withCommas(major);
  if (rem == 0) return 'Rs $formatted';
  return 'Rs $formatted.${rem.toString().padLeft(2, '0')}';
}

/// Formats minor PKR units with exact two decimal places: "Rs 550.00".
String pkrExact(dynamic minor) {
  final n = whole(minor);
  final negative = n < 0;
  final abs = n.abs();
  final major = abs ~/ 100;
  final rem = abs % 100;
  final sign = negative ? '− ' : '';
  return '${sign}Rs ${_withCommas(major)}.${rem.toString().padLeft(2, '0')}';
}

String _withCommas(int value) {
  final s = value.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final posFromRight = s.length - i;
    if (i > 0 && posFromRight % 3 == 0) buf.write(',');
    buf.write(s[i]);
  }
  return value < 0 ? '-${buf.toString()}' : buf.toString();
}

String userInitials(String? name) {
  final parts = (name ?? '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'PN';
  if (parts.length == 1) {
    final s = parts.first.toUpperCase();
    return s.length >= 2 ? s.substring(0, 2) : s;
  }
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

String shortDisplayName(String? name) {
  final parts = (name ?? '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return 'Driver';
  if (parts.length == 1) return parts.first;
  return '${parts.first} ${parts.last[0].toUpperCase()}.';
}

String bookingCode(dynamic id) {
  final raw = '$id'.replaceAll('-', '').toUpperCase();
  if (raw.isEmpty || raw == 'NULL') return '#PNC-0000';
  final tail = raw.length >= 4 ? raw.substring(0, 4) : raw.padLeft(4, '0');
  return '#PNC-$tail';
}

// Original export icon paths; Android supplies its own device chrome.
class PncIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color? color;
  const PncIcon(this.name, {super.key, this.size = 24, this.color});
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/pnc-icons/$name.png',
    width: size,
    height: size,
    color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
    colorBlendMode: BlendMode.srcIn,
    excludeFromSemantics: true,
    filterQuality: FilterQuality.high,
  );
}

/// Signature Park N' Charge logo matching Consumer PDF Page 1:
/// Vibrant emerald rounded square with bold black lightning bolt + "Park N' Charge"
/// wordmark where "N'" is highlighted in emerald green.
class PncBrandMark extends StatelessWidget {
  final double size;
  final bool showWordmark;
  final bool darkSurface;
  final String? subtitle;
  const PncBrandMark({
    super.key,
    this.size = 64,
    this.showWordmark = true,
    this.darkSurface = false,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final dark = darkSurface || t.brightness == Brightness.dark;
    final wordColor = dark ? Colors.white : colors.onSurface;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: PncPalette.emerald,
            borderRadius: BorderRadius.circular(size * 0.28),
            boxShadow: [
              BoxShadow(
                color: PncPalette.emerald.withValues(alpha: dark ? 0.35 : 0.25),
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Icon(
            Icons.bolt_rounded,
            size: size * 0.56,
            color: PncPalette.emeraldOnBright,
          ),
        ),
        if (showWordmark) ...[
          const SizedBox(height: 14),
          RichText(
            textAlign: TextAlign.center,
            text: TextSpan(
              style: t.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
                color: wordColor,
              ),
              children: const [
                TextSpan(text: 'Park '),
                TextSpan(
                  text: "N'",
                  style: TextStyle(color: PncPalette.emeraldBright),
                ),
                TextSpan(text: ' Charge'),
              ],
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              textAlign: TextAlign.center,
              style: t.textTheme.bodyMedium?.copyWith(
                color: dark ? PncPalette.darkMuted : colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ],
    );
  }
}

/// Subtle EV silhouette illustration matching Consumer PDF Page 1.
class EvSilhouetteGraphic extends StatelessWidget {
  final double width;
  final double height;
  const EvSilhouetteGraphic({super.key, this.width = 190, this.height = 56});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(
        painter: _EvSilhouettePainter(
          bodyColor: dark
              ? const Color(0xFF142A1E)
              : PncPalette.emeraldDeep.withValues(alpha: 0.14),
          wheelColor: dark ? const Color(0xFF0A1610) : const Color(0xFFD5E6DC),
          rimColor: dark ? const Color(0xFF1F3B2B) : PncPalette.emeraldDeep,
        ),
      ),
    );
  }
}

class _EvSilhouettePainter extends CustomPainter {
  final Color bodyColor;
  final Color wheelColor;
  final Color rimColor;
  const _EvSilhouettePainter({
    required this.bodyColor,
    required this.wheelColor,
    required this.rimColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final body = Path()
      ..moveTo(w * 0.08, h * 0.72)
      ..lineTo(w * 0.14, h * 0.44)
      ..quadraticBezierTo(w * 0.24, h * 0.16, w * 0.44, h * 0.16)
      ..lineTo(w * 0.64, h * 0.16)
      ..quadraticBezierTo(w * 0.78, h * 0.18, w * 0.86, h * 0.42)
      ..lineTo(w * 0.93, h * 0.50)
      ..quadraticBezierTo(w * 0.96, h * 0.68, w * 0.90, h * 0.72)
      ..close();
    canvas.drawPath(body, Paint()..color = bodyColor);

    final window = Path()
      ..moveTo(w * 0.26, h * 0.40)
      ..quadraticBezierTo(w * 0.34, h * 0.24, w * 0.48, h * 0.24)
      ..lineTo(w * 0.63, h * 0.24)
      ..quadraticBezierTo(w * 0.72, h * 0.26, w * 0.76, h * 0.40)
      ..close();
    canvas.drawPath(window, Paint()..color = wheelColor.withValues(alpha: 0.85));

    for (final cx in [w * 0.25, w * 0.75]) {
      final center = Offset(cx, h * 0.74);
      canvas.drawCircle(center, h * 0.20, Paint()..color = wheelColor);
      canvas.drawCircle(
        center,
        h * 0.19,
        Paint()
          ..color = rimColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
      canvas.drawCircle(center, h * 0.06, Paint()..color = rimColor);
    }

    // Small green bolt in center of car door
    final bolt = Path()
      ..moveTo(w * 0.51, h * 0.47)
      ..lineTo(w * 0.47, h * 0.59)
      ..lineTo(w * 0.505, h * 0.59)
      ..lineTo(w * 0.49, h * 0.69)
      ..lineTo(w * 0.54, h * 0.56)
      ..lineTo(w * 0.505, h * 0.56)
      ..close();
    canvas.drawPath(bolt, Paint()..color = PncPalette.emeraldBright);
  }

  @override
  bool shouldRepaint(covariant _EvSilhouettePainter old) =>
      old.bodyColor != bodyColor;
}

/// Vector car + Parking/Charger line-art for the 3 Service Selection cards
/// (Consumer PDF Page 2).
class ServiceCardIllustration extends StatelessWidget {
  final String serviceType; // 'parking' | 'charging' | 'combined'
  const ServiceCardIllustration({super.key, required this.serviceType});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      height: 86,
      child: CustomPaint(
        painter: _ServiceIllustrationPainter(serviceType: serviceType),
      ),
    );
  }
}

class _ServiceIllustrationPainter extends CustomPainter {
  final String serviceType;
  const _ServiceIllustrationPainter({required this.serviceType});

  @override
  void paint(Canvas canvas, Size size) {
    final isParking = serviceType == 'parking';
    final isCharging = serviceType == 'charging';
    final carStroke = Paint()
      ..color = isCharging
          ? PncPalette.chargingLime.withValues(alpha: 0.78)
          : PncPalette.parkingBlueLight.withValues(alpha: 0.82)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;

    // Car outline
    final carLeft = w * 0.06;
    final carRight = isParking ? w * 0.72 : w * 0.66;
    final cw = carRight - carLeft;
    final baseY = h * 0.80;

    final body = Path()
      ..moveTo(carLeft + cw * 0.06, baseY)
      ..lineTo(carLeft, baseY - h * 0.14)
      ..quadraticBezierTo(
        carLeft + cw * 0.04,
        baseY - h * 0.34,
        carLeft + cw * 0.22,
        baseY - h * 0.38,
      )
      ..quadraticBezierTo(
        carLeft + cw * 0.34,
        baseY - h * 0.62,
        carLeft + cw * 0.56,
        baseY - h * 0.62,
      )
      ..quadraticBezierTo(
        carLeft + cw * 0.76,
        baseY - h * 0.62,
        carLeft + cw * 0.86,
        baseY - h * 0.36,
      )
      ..quadraticBezierTo(
        carLeft + cw * 0.98,
        baseY - h * 0.32,
        carRight,
        baseY - h * 0.12,
      )
      ..lineTo(carRight - cw * 0.06, baseY);
    canvas.drawPath(body, carStroke);
    canvas.drawLine(
      Offset(carLeft + cw * 0.27, baseY),
      Offset(carLeft + cw * 0.71, baseY),
      carStroke,
    );

    // Wheels
    for (final cx in [carLeft + cw * 0.18, carLeft + cw * 0.80]) {
      canvas.drawCircle(Offset(cx, baseY), h * 0.125, carStroke);
    }

    if (isParking) {
      // Parking "P" signpost on right
      final postX = w * 0.84;
      canvas.drawLine(
        Offset(postX, h * 0.44),
        Offset(postX, h * 0.88),
        Paint()
          ..color = PncPalette.parkingBlueLight.withValues(alpha: 0.75)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round,
      );
      final signRect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(postX, h * 0.26),
          width: 34,
          height: 34,
        ),
        const Radius.circular(9),
      );
      canvas.drawRRect(
        signRect,
        Paint()..color = PncPalette.parkingBlueLight,
      );
      final tp = TextPainter(
        text: const TextSpan(
          text: 'P',
          style: TextStyle(
            color: Color(0xFF0A1436),
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(postX - tp.width / 2, h * 0.26 - tp.height / 2),
      );
    } else {
      // EV Charger pedestal + cable
      final box = RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.75, h * 0.14, w * 0.20, h * 0.68),
        const Radius.circular(10),
      );
      final chargerStroke = Paint()
        ..color = PncPalette.chargingLime.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.9;
      canvas.drawRRect(
        box,
        Paint()..color = const Color(0xFF0A2E1B).withValues(alpha: 0.75),
      );
      canvas.drawRRect(box, chargerStroke);

      // Small screen with bolt
      final screen = RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.79, h * 0.24, w * 0.12, h * 0.24),
        const Radius.circular(5),
      );
      canvas.drawRRect(
        screen,
        Paint()..color = PncPalette.chargingLime.withValues(alpha: 0.2),
      );
      final bx = w * 0.85;
      final by = h * 0.36;
      final bolt = Path()
        ..moveTo(bx + 2, by - 7)
        ..lineTo(bx - 4, by + 1)
        ..lineTo(bx, by + 1)
        ..lineTo(bx - 2, by + 7)
        ..lineTo(bx + 4, by - 1)
        ..lineTo(bx, by - 1)
        ..close();
      canvas.drawPath(bolt, Paint()..color = PncPalette.chargingLime);

      // Curved charging cable from car to pedestal
      final cable = Path()
        ..moveTo(carRight - 2, baseY - h * 0.16)
        ..cubicTo(
          w * 0.70,
          baseY - h * 0.16,
          w * 0.71,
          h * 0.64,
          w * 0.75,
          h * 0.64,
        );
      canvas.drawPath(cable, chargerStroke);
    }
  }

  @override
  bool shouldRepaint(covariant _ServiceIllustrationPainter old) =>
      old.serviceType != serviceType;
}

/// Circular emerald session countdown ring matching Consumer Page 9 & Provider Page 8.
class CircularSessionTimer extends StatelessWidget {
  final double progress; // 0..1 remaining or elapsed fraction
  final String primaryText; // e.g. "38:20"
  final String? topLabel; // e.g. "TIME LEFT" or null (shows ⚡ bolt)
  final String subtitle; // e.g. "remaining of 1 hr"
  final String slotRange; // e.g. "4:00 – 5:00 PM PKT"
  final double size;

  const CircularSessionTimer({
    super.key,
    required this.progress,
    required this.primaryText,
    this.topLabel,
    required this.subtitle,
    required this.slotRange,
    this.size = 216,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(
          progress: progress.clamp(0.04, 1.0),
          trackColor: dark
              ? const Color(0xFF17271F)
              : PncPalette.emeraldSoftLight,
          activeColor: PncPalette.emeraldBright,
        ),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (topLabel != null)
                  Text(
                    topLabel!,
                    style: t.textTheme.labelSmall?.copyWith(
                      color: PncPalette.emeraldBright,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w700,
                      fontSize: 10.5,
                    ),
                  )
                else
                  const Icon(
                    Icons.bolt_rounded,
                    color: PncPalette.emeraldBright,
                    size: 20,
                  ),
                const SizedBox(height: 4),
                Text(
                  primaryText,
                  style: t.textTheme.displaySmall?.copyWith(
                    fontSize: 38,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.0,
                    height: 1.05,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 4),
                Text(
                  slotRange,
                  textAlign: TextAlign.center,
                  style: t.textTheme.labelSmall?.copyWith(
                    color: dark
                        ? PncPalette.emeraldBright
                        : PncPalette.emeraldDeep,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  final Color trackColor;
  final Color activeColor;
  const _RingPainter({
    required this.progress,
    required this.trackColor,
    required this.activeColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = 11.0;
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = (math.min(size.width, size.height) - stroke) / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    final sweep = 2 * math.pi * progress;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.progress != progress ||
      old.trackColor != trackColor ||
      old.activeColor != activeColor;
}

/// Circular back button matching every PDF screen header.
class PncBackButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final bool darkOverlay;
  const PncBackButton({super.key, this.onPressed, this.darkOverlay = false});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = darkOverlay || t.brightness == Brightness.dark;
    return Tooltip(
      message: MaterialLocalizations.of(context).backButtonTooltip,
      child: Material(
        color: dark
            ? Colors.white.withValues(alpha: 0.1)
            : t.colorScheme.surface,
        shape: CircleBorder(
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.16)
                : PncAccentTheme.of(context).hairline,
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed ?? () => Navigator.of(context).maybePop(),
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(
              Icons.chevron_left_rounded,
              size: 24,
              color: dark ? Colors.white : t.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

/// The 3-horizontal-pill menu button on the top right requested by the user.
class PncPillMenuButton extends StatelessWidget {
  final VoidCallback onPressed;
  final bool darkSurface;
  const PncPillMenuButton({
    super.key,
    required this.onPressed,
    this.darkSurface = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = darkSurface || t.brightness == Brightness.dark;
    final barColor = dark ? Colors.white : t.colorScheme.onSurface;
    return Semantics(
      button: true,
      label: PncStrings.of(context).openMenu,
      child: Material(
        key: const ValueKey('top-right-menu'),
        color: dark ? Colors.white.withValues(alpha: 0.08) : t.colorScheme.surface,
        shape: CircleBorder(
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.14)
                : PncAccentTheme.of(context).hairline,
          ),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _pill(18, barColor),
                const SizedBox(height: 3.5),
                _pill(14, PncPalette.emeraldBright),
                const SizedBox(height: 3.5),
                _pill(18, barColor),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(double w, Color c) => Container(
    width: w,
    height: 2.6,
    decoration: BoxDecoration(
      color: c,
      borderRadius: BorderRadius.circular(99),
    ),
  );
}

enum PncTone { green, blue, amber, red, neutral }

/// Compact status pill badge used across all Consumer and Provider screens.
class PncBadgePill extends StatelessWidget {
  final String text;
  final PncTone tone;
  final IconData? icon;
  const PncBadgePill(
    this.text, {
    super.key,
    this.tone = PncTone.green,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (Color bg, Color fg, Color? border) = switch (tone) {
      PncTone.green => (
        dark ? PncPalette.emeraldSoftDark : PncPalette.emeraldSoftLight,
        dark ? PncPalette.emeraldBright : PncPalette.emeraldDeep,
        dark ? PncPalette.emeraldBorderDark : null,
      ),
      PncTone.blue => (
        dark ? PncPalette.parkingSoftDark : PncPalette.parkingSoftLight,
        dark ? PncPalette.parkingBlueLight : PncPalette.parkingInkLight,
        null,
      ),
      PncTone.amber => (
        dark ? PncPalette.darkAmberSoft : PncPalette.amberSoft,
        dark ? PncPalette.darkAmberInk : PncPalette.amberInk,
        dark ? PncPalette.darkAmberBorder : null,
      ),
      PncTone.red => (
        dark ? PncPalette.darkRedSoft : PncPalette.redSoft,
        dark ? PncPalette.darkRedInk : PncPalette.redInk,
        dark ? PncPalette.darkRedBorder : PncPalette.redBorder,
      ),
      PncTone.neutral => (
        dark ? PncPalette.darkFill : PncPalette.fill,
        dark ? PncPalette.darkMuted : PncPalette.mutedInk,
        null,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
        border: border != null ? Border.all(color: border) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fg,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Top-left Eng | اردو full-pill toggle. Always LTR so visual position stays
/// identical in English and Urdu.
class LanguagePill extends StatelessWidget {
  const LanguagePill({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.maybeOf(context);
    final isUrdu = controller?.isUrdu ?? false;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = PncAccentTheme.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);

    Widget segment(String text, bool active, String code) => Semantics(
      button: true,
      selected: active,
      label: code == 'ur'
          ? 'Switch language to Urdu'
          : 'Switch language to English',
      child: GestureDetector(
        key: ValueKey('lang-$code'),
        behavior: HitTestBehavior.opaque,
        onTap: () => controller?.selectLanguage(code),
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 30, minWidth: 42),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
          decoration: BoxDecoration(
            color: active ? PncPalette.emerald : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            text,
            style: theme.textTheme.labelMedium?.copyWith(
              fontSize: 12,
              color: active
                  ? PncPalette.emeraldOnBright
                  : colors.onSurfaceVariant,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        key: const ValueKey('language-pill'),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: accent.controlTrack,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: accent.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            segment('Eng', !isUrdu, 'en'),
            segment('اردو', isUrdu, 'ur'),
          ],
        ),
      ),
    );
  }
}

/// Consistent top bar keeping top-left control and top-right 3-horizontal-pill
/// menu in fixed physical positions across LTR and RTL.
class GuidedTopBar extends StatelessWidget {
  final VoidCallback onOpenMenu;
  final Widget? leading;
  final Widget? center;
  final Widget? trailingExtra;
  final EdgeInsets padding;
  final bool floating;

  const GuidedTopBar({
    super.key,
    required this.onOpenMenu,
    this.leading,
    this.center,
    this.trailingExtra,
    this.padding = const EdgeInsets.fromLTRB(18, 10, 16, 6),
    this.floating = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final leftWidget = leading ?? const LanguagePill();

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: floating ? const EdgeInsets.fromLTRB(16, 8, 16, 8) : padding,
        child: Row(
          children: [
            if (floating)
              Container(
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: leftWidget,
              )
            else
              leftWidget,
            if (center != null) ...[
              const SizedBox(width: 8),
              Expanded(child: center!),
              const SizedBox(width: 8),
            ] else
              const Spacer(),
            if (trailingExtra != null) ...[
              trailingExtra!,
              const SizedBox(width: 8),
            ],
            PncPillMenuButton(onPressed: onOpenMenu),
          ],
        ),
      ),
    );
  }
}

class ConsumerFooter extends StatelessWidget {
  final Widget child;
  const ConsumerFooter({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final accent = PncAccentTheme.of(context);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: t.colorScheme.surface,
        border: Border(top: BorderSide(color: accent.hairline, width: 0.8)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );
  }
}

class ServiceBadge extends StatelessWidget {
  final String service;
  const ServiceBadge(this.service, {super.key});
  @override
  Widget build(BuildContext context) {
    final l10n = PncStrings.of(context);
    final tone = switch (service) {
      'parking' => PncTone.blue,
      'charging' => PncTone.green,
      _ => PncTone.green,
    };
    final icon = switch (service) {
      'parking' => Icons.local_parking_rounded,
      'charging' => Icons.bolt_rounded,
      _ => Icons.ev_station_rounded,
    };
    return PncBadgePill(l10n.serviceName(service), tone: tone, icon: icon);
  }
}

String listingRate(Json l) =>
    '${pkrShort(l['rate_minor'])}/${whole(l['unit_minutes'] ?? 60) == 60 ? 'hr' : '${whole(l['unit_minutes'] ?? 60)}m'}';

String compactRate(Json l) {
  final major = whole(l['rate_minor']) ~/ 100;
  final unit = whole(l['unit_minutes'] ?? 60);
  final suffix = unit == 60
      ? 'hr'
      : unit == 1440
          ? 'day'
          : '${unit}m';
  return 'Rs $major/$suffix';
}

class ListingPhoto extends StatefulWidget {
  final Json listing;
  final double height;
  const ListingPhoto({super.key, required this.listing, this.height = 116});
  @override
  State<ListingPhoto> createState() => _ListingPhotoState();
}

class _ListingPhotoState extends State<ListingPhoto> {
  Future<Uint8List>? photo;
  Object? apiIdentity;
  String? fileId;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(covariant ListingPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    _load();
  }

  void _load() {
    final api = AppScope.of(context).api;
    final files = records(widget.listing['photos'])
        .where(
          (f) =>
              f['scan_status'] == 'clean' &&
              f['removed_at'] == null &&
              f['superseded_at'] == null,
        )
        .toList();
    final id = files.isEmpty ? null : '${files.first['id']}';
    if (apiIdentity == api && fileId == id) return;
    apiIdentity = api;
    fileId = id;
    photo = id == null
        ? null
        : () async {
            final signed = await api.edge('files', {'id': id});
            return api.downloadEvidence(Uri.parse('${signed['url']}'));
          }();
  }

  @override
  Widget build(BuildContext context) {
    final isParking = widget.listing['service_type'] == 'parking';
    final placeholder = Semantics(
      label: 'Listing photo unavailable',
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isParking
                ? const [
                    PncPalette.parkingBlueCardTop,
                    PncPalette.parkingBlueCardBottom,
                  ]
                : const [
                    PncPalette.chargingCardTop,
                    PncPalette.chargingCardBottom,
                  ],
          ),
        ),
        child: Center(
          child: Icon(
            isParking ? Icons.local_parking_rounded : Icons.bolt_rounded,
            size: 34,
            color: isParking
                ? PncPalette.parkingBlueLight
                : PncPalette.emeraldBright,
          ),
        ),
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: photo == null
            ? placeholder
            : FutureBuilder<Uint8List>(
                future: photo,
                builder: (context, state) => state.hasData
                    ? Image.memory(
                        state.data!,
                        fit: BoxFit.cover,
                        semanticLabel: 'Listing photo',
                        errorBuilder: (_, e, s) => placeholder,
                      )
                    : placeholder,
              ),
      ),
    );
  }
}

class ListingSummaryCard extends StatelessWidget {
  final Json listing;
  final VoidCallback? onTap;
  final bool highlighted;
  const ListingSummaryCard({
    super.key,
    required this.listing,
    this.onTap,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final accent = PncAccentTheme.of(context);
    final l = listing;
    final service = '${l['service_type'] ?? 'parking'}';
    final resources = records(l['resources']);
    final chargers = resources.where((r) => r['kind'] == 'charging').toList();
    final parking = resources.where((r) => r['kind'] == 'parking').toList();
    final totalSlots = resources.fold<int>(
      0,
      (sum, r) => sum + whole(r['capacity']),
    );
    final rateLabel = pkrShort(l['rate_minor']);
    final unitMin = whole(l['unit_minutes'] ?? 60);
    final unitSuffix = unitMin == 60 ? 'per hour' : 'per $unitMin min';

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: highlighted ? PncPalette.emerald : accent.hairline,
          width: highlighted ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              '${l['title'] ?? 'Approved Hub'}',
                              style: t.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (l['available'] != false)
                              const PncBadgePill('Approved'),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            if ('${l['address'] ?? ''}'.isNotEmpty)
                              '${l['address']}',
                            if (l['distance_km'] != null)
                              '~${number(l['distance_km']).toStringAsFixed(1)} km',
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        rateLabel,
                        style: t.textTheme.titleLarge?.copyWith(
                          color: highlighted
                              ? (t.brightness == Brightness.dark
                                  ? PncPalette.emeraldBright
                                  : PncPalette.emeraldDeep)
                              : colors.onSurface,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(unitSuffix, style: t.textTheme.labelSmall),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (chargers.isNotEmpty)
                    PncBadgePill(
                      '${chargers.first['connector'] ?? 'EV'} · ${chargers.first['power_kw'] ?? 22} kW',
                      tone: PncTone.green,
                    )
                  else if (service != 'parking')
                    const PncBadgePill('EV Charger', tone: PncTone.green),
                  if (parking.isNotEmpty || service != 'charging')
                    PncBadgePill(
                      parking.isNotEmpty
                          ? '${parking.first['label'] ?? 'Covered Parking'}'
                          : 'Covered Parking',
                      tone: PncTone.blue,
                    ),
                  if (totalSlots > 0)
                    PncBadgePill(
                      '$totalSlots ${totalSlots == 1 ? 'slot' : 'slots'} open',
                      tone: PncTone.neutral,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: accent.hairline),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        ratingText(l['rating'], l['review_count']),
                        if ('${l['provider_name'] ?? ''}'.isNotEmpty)
                          shortDisplayName('${l['provider_name']}'),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  Text(
                    highlighted ? 'Select →' : 'View →',
                    style: t.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: highlighted
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DetailRows extends StatelessWidget {
  final Map<String, dynamic> values;
  const DetailRows(this.values, {super.key});
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          for (final e in values.entries.where((e) => e.value != null))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      e.key,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Text(
                      '${e.value}',
                      textAlign: TextAlign.end,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

DateTime? _local(dynamic value) =>
    DateTime.tryParse('$value')?.toUtc().add(const Duration(hours: 5));

String bookingDate(dynamic value) {
  final d = _local(value);
  if (d == null) return '—';
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]} ${d.year}';
}

String bookingClock(dynamic value) {
  final d = _local(value);
  if (d == null) return '—';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  final m = d.minute.toString().padLeft(2, '0');
  final suffix = d.hour >= 12 ? 'PM' : 'AM';
  return '$h:$m $suffix';
}

class BookingStatusHeader extends StatelessWidget {
  final Json booking;
  const BookingStatusHeader({super.key, required this.booking});
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final colors = t.colorScheme;
    final l10n = PncStrings.of(context);
    final pending = booking['status'] == 'pending';
    final dark = t.brightness == Brightness.dark;
    final amberBg = dark ? PncPalette.darkAmberSoft : PncPalette.amberSoft;
    final amberFg = dark ? PncPalette.darkAmberInk : PncPalette.amberInk;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: PncPalette.emerald,
            ),
            child: Icon(
              pending ? Icons.schedule_rounded : Icons.check_rounded,
              size: 34,
              color: PncPalette.emeraldOnBright,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            pending ? l10n.awaitingApproval : l10n.confirmedStatus,
            textAlign: TextAlign.center,
            style: t.textTheme.headlineMedium,
          ),
          const SizedBox(height: 6),
          Text(
            pending ? l10n.awaitingApprovalBody : l10n.confirmedBody,
            textAlign: TextAlign.center,
            style: t.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          if (pending)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: amberBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: amberFg.withValues(alpha: dark ? 0.35 : 0.25),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.hourglass_top_rounded,
                        size: 16,
                        color: amberFg,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          l10n.awaitingApproval,
                          textAlign: TextAlign.center,
                          style: t.textTheme.labelLarge?.copyWith(
                            color: amberFg,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${bookingDate(booking['starts_at'])} · ${bookingClock(booking['starts_at'])}–${bookingClock(booking['ends_at'])} PKT',
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodySmall?.copyWith(color: amberFg),
                  ),
                ],
              ),
            )
          else
            PncBadgePill(
              '${l10n.confirmedStatus} · ${bookingDate(booking['starts_at'])} · ${bookingClock(booking['starts_at'])}–${bookingClock(booking['ends_at'])}',
              icon: Icons.check_circle_rounded,
            ),
        ],
      ),
    );
  }
}
