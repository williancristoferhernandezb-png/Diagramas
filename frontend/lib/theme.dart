import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

// ---------- Design tokens: Solana nocturno con acabado Apple ----------
// Fondo negro con un tinte azul muy leve (no negro puro), superficies opacas
// separadas por hairlines y el gradiente de Solana reservado para momentos de marca.

const bgCanvas = Color(0xFF060609);
const bgShell = Color(0xFF09090D);
const surface1 = Color(0xFF111117);
const surface2 = Color(0xFF191921);
const surface3 = Color(0xFF25252F);

const borderSubtle = Color(0x14FFFFFF); // 8 % hairline
const borderStrong = Color(0x29FFFFFF); // 16 %

const textPrimary = Color(0xFFF5F5F7);
const textSecondary = Color(0xA3EBEBF5); // 64 %
const textMuted = Color(0x66EBEBF5); // 40 %

// Marca Solana
const solPurple = Color(0xFF9945FF);
const solGreen = Color(0xFF14F195);
const solTeal = Color(0xFF00C2FF);

const accentPrimary = Color(0xFFB18BFF); // violeta legible sobre negro (links, iconos activos)
const accentDeep = solPurple; // rellenos de acento
const yieldGreen = solGreen;
const yieldMint = solGreen;
const statusWarn = Color(0xFFFFB547);
const statusDanger = Color(0xFFFF5D6C);
const statusInfo = Color(0xFF4CC9FF);
const systemIndigo = Color(0xFF7C7CFF);
const systemPink = Color(0xFFFF5FA2);
const systemPurple = Color(0xFFC77DFF);
const systemYellow = Color(0xFFFFD84D);

// Alias retrocompatibles usados en pantallas
const purple = accentPrimary;
const green = yieldMint;
const bg = bgCanvas;
const card = surface1;

/// Gradiente oficial de Solana (violeta → verde).
const solanaGradient = LinearGradient(
  colors: [solPurple, Color(0xFF6E7CFF), solGreen],
  stops: [0, 0.5, 1],
  begin: Alignment.bottomLeft,
  end: Alignment.topRight,
);
const grad = solanaGradient;

/// Tarjeta hero: superficie con un velo violeta casi imperceptible arriba a la izquierda.
const heroCardGradient = LinearGradient(
  colors: [Color(0xFF1A1428), surface1, Color(0xFF0F1A17)],
  stops: [0, 0.55, 1],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

// ---------- Tipografía ----------
const fontUi = 'Inter';
const fontDisplay = 'InterDisplay';
const fontMono = 'JetBrainsMono';

const tabularStyle = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
const monoStyle = TextStyle(fontFamily: fontMono, fontFeatures: [FontFeature.tabularFigures()], letterSpacing: -0.2);

/// Cifra protagonista (saldos grandes).
const heroNumberStyle = TextStyle(
  fontFamily: fontDisplay,
  fontSize: 44,
  fontWeight: FontWeight.w700,
  letterSpacing: -1.6,
  height: 1.0,
  fontFeatures: [FontFeature.tabularFigures()],
);

/// Título de pantalla (estilo "Large Title" de iOS).
const largeTitleStyle = TextStyle(fontFamily: fontDisplay, fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -0.9, height: 1.1);

/// Encabezado de sección.
const sectionTitleStyle = TextStyle(fontFamily: fontDisplay, fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.45);

/// Etiqueta pequeña en mayúsculas (overline).
const overlineStyle = TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, letterSpacing: 0.6, color: textMuted);

// ---------- Movimiento ----------
const motionFast = Duration(milliseconds: 160);
const motionBase = Duration(milliseconds: 260);
const motionCurve = Curves.easeOutCubic;

class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();
  @override
  Set<PointerDeviceKind> get dragDevices => const {
    PointerDeviceKind.touch,
    PointerDeviceKind.mouse,
    PointerDeviceKind.trackpad,
    PointerDeviceKind.stylus,
    PointerDeviceKind.unknown,
  };

  // rebote elástico estilo iOS en todas las plataformas
  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    fontFamily: fontUi,
    colorScheme: const ColorScheme.dark(
      primary: accentPrimary,
      onPrimary: bgCanvas,
      secondary: yieldGreen,
      onSecondary: bgCanvas,
      surface: bgCanvas,
      onSurface: textPrimary,
      surfaceContainerHighest: surface2,
      outline: borderStrong,
      error: statusDanger,
    ),
  );
  final ff = base.textTheme.bodyMedium!.copyWith(fontFamily: fontUi);
  final shape14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));

  TextStyle? display(TextStyle? s, double size, double tracking) =>
      s?.copyWith(fontFamily: fontDisplay, fontSize: size, fontWeight: FontWeight.w700, letterSpacing: tracking);

  return base.copyWith(
    scaffoldBackgroundColor: bgCanvas,
    splashFactory: NoSplash.splashFactory, // resalta, no hace ripple
    highlightColor: Colors.white.withValues(alpha: 0.05),
    hoverColor: Colors.white.withValues(alpha: 0.035),
    focusColor: accentPrimary.withValues(alpha: 0.22),
    splashColor: Colors.transparent,
    dividerColor: borderSubtle,
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: surface3,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderSubtle),
      ),
      textStyle: ff.copyWith(color: textPrimary, fontSize: 12, fontWeight: FontWeight.w500),
      waitDuration: const Duration(milliseconds: 600),
    ),
    textTheme: base.textTheme
        .apply(bodyColor: textPrimary, displayColor: textPrimary, fontFamily: fontUi)
        .copyWith(
          displayLarge: display(base.textTheme.displayLarge, 48, -1.6),
          displayMedium: display(base.textTheme.displayMedium, 40, -1.3),
          displaySmall: display(base.textTheme.displaySmall, 34, -1.0),
          headlineLarge: display(base.textTheme.headlineLarge, 30, -0.8),
          headlineMedium: display(base.textTheme.headlineMedium, 26, -0.65),
          headlineSmall: display(base.textTheme.headlineSmall, 22, -0.5),
          bodyLarge: base.textTheme.bodyLarge?.copyWith(fontFamily: fontUi, fontSize: 17, letterSpacing: -0.25, color: textPrimary),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(fontFamily: fontUi, fontSize: 15, letterSpacing: -0.15, color: textPrimary),
          titleMedium: base.textTheme.titleMedium?.copyWith(
            fontFamily: fontUi,
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.3,
            color: textPrimary,
          ),
        ),
    cardTheme: const CardThemeData(
      color: surface1,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        side: BorderSide(color: borderSubtle),
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: textSecondary,
      titleTextStyle: ff.copyWith(fontSize: 16, color: textPrimary, letterSpacing: -0.25),
      subtitleTextStyle: ff.copyWith(fontSize: 13, color: textSecondary, letterSpacing: -0.05),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bgCanvas,
      foregroundColor: textPrimary,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: true,
      iconTheme: const IconThemeData(color: textPrimary),
      actionsIconTheme: const IconThemeData(color: textPrimary),
      titleTextStyle: ff.copyWith(color: textPrimary, fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.35),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface1,
      hintStyle: ff.copyWith(color: textMuted),
      labelStyle: ff.copyWith(color: textSecondary),
      floatingLabelStyle: ff.copyWith(color: accentPrimary),
      helperStyle: ff.copyWith(color: textSecondary, fontSize: 12),
      prefixIconColor: textSecondary,
      suffixIconColor: textSecondary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: accentPrimary, width: 1.4),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: statusDanger, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: statusDanger, width: 1.4),
      ),
    ),
    // CTA principal: blanco sobre negro, como Apple. Uno por pantalla.
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: textPrimary,
        foregroundColor: bgCanvas,
        disabledBackgroundColor: surface2,
        disabledForegroundColor: textMuted,
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        elevation: 0,
        shape: shape14,
        textStyle: ff.copyWith(fontWeight: FontWeight.w600, fontSize: 16, letterSpacing: -0.25),
      ),
    ),
    // Botón secundario "de vidrio": relleno tenue + hairline, texto blanco.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: textPrimary,
        backgroundColor: Colors.white.withValues(alpha: 0.05),
        disabledForegroundColor: textMuted,
        side: const BorderSide(color: borderSubtle),
        minimumSize: const Size(48, 52),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: shape14,
        textStyle: ff.copyWith(fontWeight: FontWeight.w600, fontSize: 15.5, letterSpacing: -0.2),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accentPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: ff.copyWith(fontWeight: FontWeight.w600, fontSize: 15, letterSpacing: -0.15),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: textPrimary)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: textPrimary,
      foregroundColor: bgCanvas,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const StadiumBorder(),
      extendedTextStyle: ff.copyWith(fontWeight: FontWeight.w600, fontSize: 15.5, letterSpacing: -0.25),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface1,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: borderSubtle),
      ),
      titleTextStyle: ff.copyWith(fontSize: 18, fontWeight: FontWeight.w600, color: textPrimary, letterSpacing: -0.35),
      contentTextStyle: ff.copyWith(fontSize: 14, color: textSecondary, height: 1.4),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: surface1,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: Color(0xB3000000),
      showDragHandle: true,
      dragHandleColor: Color(0x40EBEBF5),
      dragHandleSize: Size(36, 5),
      constraints: BoxConstraints(maxWidth: 560),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        side: BorderSide(color: borderSubtle),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: surface3,
      contentTextStyle: ff.copyWith(color: textPrimary, fontWeight: FontWeight.w500, fontSize: 14, letterSpacing: -0.1),
      actionTextColor: accentPrimary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: borderSubtle),
      ),
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.hovered) ? borderStrong : const Color(0x1AFFFFFF)),
      thickness: const WidgetStatePropertyAll(4),
      radius: const Radius.circular(99),
    ),
    // Tab bar: sin indicador; activo en blanco, inactivo atenuado.
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: const Color(0xF20A0A0F),
      height: 62,
      elevation: 0,
      indicatorColor: Colors.transparent,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? textPrimary : const Color(0xFF6B6B76), size: 24),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => ff.copyWith(
          color: s.contains(WidgetState.selected) ? textPrimary : const Color(0xFF6B6B76),
          fontSize: 10.5,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
          letterSpacing: 0,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: bgShell,
      indicatorColor: Colors.white.withValues(alpha: 0.07),
      selectedIconTheme: const IconThemeData(color: textPrimary),
      unselectedIconTheme: const IconThemeData(color: Color(0xFF6B6B76)),
      selectedLabelTextStyle: ff.copyWith(color: textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
      unselectedLabelTextStyle: ff.copyWith(color: const Color(0xFF6B6B76), fontSize: 12, fontWeight: FontWeight.w500),
    ),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      backgroundColor: surface1,
      selectedColor: textPrimary,
      secondarySelectedColor: textPrimary,
      side: const BorderSide(color: borderSubtle),
      shape: const StadiumBorder(),
      labelStyle: ff.copyWith(color: textPrimary, fontSize: 13.5, fontWeight: FontWeight.w500, letterSpacing: -0.1),
      secondaryLabelStyle: ff.copyWith(color: bgCanvas, fontSize: 13.5, fontWeight: FontWeight.w600, letterSpacing: -0.1),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? const Color(0xFF12C27A) : surface3),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbIcon: const WidgetStatePropertyAll(null),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accentPrimary,
      inactiveTrackColor: surface3,
      thumbColor: Colors.white,
      overlayColor: Colors.white.withValues(alpha: 0.08),
      trackHeight: 4,
      tickMarkShape: SliderTickMarkShape.noTickMark,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 13, elevation: 3, pressedElevation: 4),
      showValueIndicator: ShowValueIndicator.never,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? surface3 : surface1),
        foregroundColor: const WidgetStatePropertyAll(textPrimary),
        side: const WidgetStatePropertyAll(BorderSide(color: borderSubtle)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        textStyle: WidgetStatePropertyAll(ff.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      labelStyle: ff.copyWith(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: -0.15),
      unselectedLabelStyle: ff.copyWith(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: -0.15),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: accentPrimary, linearTrackColor: surface3),
    checkboxTheme: CheckboxThemeData(
      shape: const CircleBorder(),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accentDeep : Colors.transparent),
      side: const BorderSide(color: textMuted, width: 1.5),
    ),
    radioTheme: const RadioThemeData(fillColor: WidgetStatePropertyAll(accentPrimary)),
    dividerTheme: const DividerThemeData(color: borderSubtle, thickness: 0.5, space: 1),
    badgeTheme: const BadgeThemeData(
      backgroundColor: accentDeep,
      textColor: Colors.white,
      textStyle: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
    ),
  );
}

// ---------- Responsive Breakpoints & Adaptive Containers ----------

bool isCompact(BuildContext context) => MediaQuery.sizeOf(context).width < 600;
bool isExpanded(BuildContext context) => MediaQuery.sizeOf(context).width >= 960;

class ResponsiveCenter extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry padding;
  const ResponsiveCenter({super.key, required this.child, this.maxWidth = 960, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Shows a scrollable BottomSheet on mobile (<600px) and a crisp centered Dialog on desktop/tablet.
Future<T?> showAdaptiveModal<T>(BuildContext context, {required Widget Function(BuildContext dialogContext) builder, double maxWidth = 480}) {
  if (isCompact(context)) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) => SingleChildScrollView(padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + MediaQuery.of(c).viewInsets.bottom), child: builder(c)),
    );
  }
  return showDialog<T>(
    context: context,
    builder: (c) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, maxHeight: MediaQuery.sizeOf(c).height * 0.88),
        child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: builder(c)),
      ),
    ),
  );
}

// ---------- Shared UI Primitives ----------

// Tonos profundos para que las iniciales blancas siempre tengan contraste.
const _avatarColors = [
  Color(0xFF7C3AED),
  Color(0xFF0E9F6E),
  Color(0xFF0284C7),
  Color(0xFFDB2777),
  Color(0xFF4F46E5),
  Color(0xFFD97706),
  Color(0xFF9333EA),
];

/// Avatar con iniciales (sin emojis). El color sale del nombre, así es estable entre pantallas.
/// [gapColor] es el color del aro separador cuando se apilan avatares: debe coincidir con el fondo.
class Avatar extends StatelessWidget {
  final String name;
  final double size;
  final bool dim;
  final Color? ringColor;
  final Color gapColor;
  const Avatar(this.name, {super.key, this.size = 40, this.dim = false, this.ringColor, this.gapColor = surface1});

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.length == 1 ? parts.first.substring(0, 1) : parts.first[0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = _avatarColors[name.codeUnits.fold(0, (a, b) => a + b) % _avatarColors.length];
    final gap = size > 26 ? 2.0 : 1.5;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: dim ? const [surface3, surface2] : [Color.lerp(c, Colors.white, 0.14)!, Color.lerp(c, Colors.black, 0.22)!],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: Border.all(
          color: ringColor != null ? gapColor : Colors.white.withValues(alpha: dim ? 0.06 : 0.12),
          width: ringColor != null ? gap : 0.75,
        ),
        boxShadow: ringColor != null ? [BoxShadow(color: ringColor!, spreadRadius: size > 26 ? 1.5 : 1)] : null,
      ),
      child: Text(
        initials,
        style: TextStyle(
          fontSize: size * (initials.length > 1 ? 0.36 : 0.42),
          fontWeight: FontWeight.w600,
          color: dim ? textMuted : Colors.white,
          letterSpacing: -0.2,
          height: 1,
        ),
      ),
    );
  }
}

/// Tipos de plan con su ícono y color de acento.
const groupKinds = <String, (String, IconData, Color)>{
  'viaje': ('Viaje', Icons.flight_rounded, statusInfo),
  'cena': ('Cena', Icons.restaurant_rounded, statusWarn),
  'cumple': ('Cumple', Icons.cake_rounded, systemPink),
  'casa': ('Casa', Icons.home_rounded, solGreen),
  'fiesta': ('Fiesta', Icons.celebration_rounded, systemPurple),
  'escapada': ('Escapada', Icons.landscape_rounded, systemIndigo),
};

/// Ícono del bote: cuadrado redondeado de vidrio teñido con el color del plan.
class GroupGlyph extends StatelessWidget {
  final String kind;
  final double size;
  const GroupGlyph(this.kind, {super.key, this.size = 44});
  @override
  Widget build(BuildContext context) {
    final (_, icon, color) = groupKinds[kind] ?? groupKinds['viaje']!;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.3),
        gradient: LinearGradient(
          colors: [color.withValues(alpha: 0.26), color.withValues(alpha: 0.10)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: color.withValues(alpha: 0.32), width: 0.8),
      ),
      child: Icon(icon, color: Color.lerp(color, Colors.white, 0.15), size: size * 0.5),
    );
  }
}

/// Texto pintado con el gradiente de Solana (solo para momentos de marca).
class GradText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final Gradient gradient;
  const GradText(this.text, {super.key, this.style, this.gradient = solanaGradient});
  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (r) => gradient.createShader(Rect.fromLTWH(0, 0, r.width, r.height)),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (style ?? const TextStyle()).copyWith(color: Colors.white),
    ),
  );
}

/// Marca de Solana (tres barras inclinadas con el gradiente oficial).
class SolanaMark extends StatelessWidget {
  final double size;
  final bool mono;
  const SolanaMark({super.key, this.size = 18, this.mono = false});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(size, size * 0.78), painter: _SolanaPainter(mono));
}

class _SolanaPainter extends CustomPainter {
  final bool mono;
  _SolanaPainter(this.mono);
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final bar = h * 0.24, gapY = (h - bar * 3) / 2, skew = w * 0.2;
    final paint = Paint()
      ..isAntiAlias = true
      ..shader = mono ? null : solanaGradient.createShader(Offset.zero & s);
    if (mono) paint.color = textPrimary;
    Path right(double y) => Path()
      ..moveTo(skew, y)
      ..lineTo(w, y)
      ..lineTo(w - skew, y + bar)
      ..lineTo(0, y + bar)
      ..close();
    Path left(double y) => Path()
      ..moveTo(0, y)
      ..lineTo(w - skew, y)
      ..lineTo(w, y + bar)
      ..lineTo(skew, y + bar)
      ..close();
    canvas.drawPath(right(0), paint);
    canvas.drawPath(left(bar + gapY), paint);
    canvas.drawPath(right((bar + gapY) * 2), paint);
  }

  @override
  bool shouldRepaint(_SolanaPainter o) => o.mono != mono;
}

/// Marca de Pernil: hocico geométrico + orejas Solana sobre fondo obsidiana.
class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 30});
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: bgCanvas,
      borderRadius: BorderRadius.circular(size * 0.27),
      border: Border.all(color: Colors.white.withValues(alpha: 0.14), width: 1),
      boxShadow: [BoxShadow(color: solPurple.withValues(alpha: 0.28), blurRadius: size * 0.48, offset: Offset(0, size * 0.1))],
    ),
    child: CustomPaint(painter: _SplitCoinPainter()),
  );
}

class _SplitCoinPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;
    final earPaint = Paint()
      ..shader = const LinearGradient(
        colors: [solPurple, Color(0xFF6E7CFF), solGreen],
        stops: [0.0, 0.5, 1.0],
      ).createShader(Rect.fromLTWH(w * 0.26, h * 0.24, w * 0.48, h * 0.10));

    // Orejas minimalistas en ángulo Solana (21°) centradas sobre el hocico.
    final leftEar = Path()
      ..moveTo(w * 0.265, h * 0.245)
      ..lineTo(w * 0.415, h * 0.245)
      ..lineTo(w * 0.435, h * 0.312)
      ..lineTo(w * 0.285, h * 0.312)
      ..close();
    final rightEar = Path()
      ..moveTo(w * 0.585, h * 0.245)
      ..lineTo(w * 0.735, h * 0.245)
      ..lineTo(w * 0.715, h * 0.312)
      ..lineTo(w * 0.565, h * 0.312)
      ..close();
    canvas.drawPath(leftEar, earPaint);
    canvas.drawPath(rightEar, earPaint);

    // Hocico cápsula limpio + dos ranuras verticales de bóveda.
    final snout = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.185, h * 0.358, w * 0.63, h * 0.39),
      Radius.circular(w * 0.185),
    );
    canvas.drawRRect(snout, Paint()..color = textPrimary);

    final slotPaint = Paint()..color = bgCanvas;
    final slotW = w * 0.082;
    final slotH = h * 0.195;
    final slotY = h * 0.456;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.345, slotY, slotW, slotH), Radius.circular(slotW * 0.5)),
      slotPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.573, slotY, slotW, slotH), Radius.circular(slotW * 0.5)),
      slotPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Logotipo completo: marca + nombre. El nombre se recorta si no cabe.
class BrandLockup extends StatelessWidget {
  final double size;
  const BrandLockup({super.key, this.size = 28});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      BrandMark(size: size),
      SizedBox(width: size * 0.36),
      Flexible(
        child: Text(
          'Pernil',
          maxLines: 1,
          overflow: TextOverflow.fade,
          softWrap: false,
          style: TextStyle(fontFamily: fontDisplay, fontSize: size * 0.72, fontWeight: FontWeight.w700, letterSpacing: -0.5, height: 1),
        ),
      ),
    ],
  );
}

/// Píldora de red: "Solana Devnet" con punto de estado.
class NetworkPill extends StatelessWidget {
  final String label;
  final bool live;
  const NetworkPill({super.key, this.label = 'Devnet', this.live = true});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: borderSubtle),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SolanaMark(size: 12),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary, letterSpacing: -0.05),
        ),
        const SizedBox(width: 6),
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            color: live ? solGreen : textMuted,
            shape: BoxShape.circle,
            boxShadow: live ? [BoxShadow(color: solGreen.withValues(alpha: 0.6), blurRadius: 6)] : null,
          ),
        ),
      ],
    ),
  );
}

/// Halo de color difuso para dar profundidad al fondo (violeta arriba, verde abajo).
class AmbientGlow extends StatelessWidget {
  final Widget child;
  final double intensity;
  const AmbientGlow({super.key, required this.child, this.intensity = 1});
  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(-0.9, -1.05),
                radius: 1.1,
                colors: [
                  solPurple.withValues(alpha: 0.16 * intensity),
                  solPurple.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ),
      Positioned.fill(
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(1.1, 1.1),
                radius: 1.0,
                colors: [
                  solGreen.withValues(alpha: 0.07 * intensity),
                  solGreen.withValues(alpha: 0),
                ],
              ),
            ),
          ),
        ),
      ),
      child,
    ],
  );
}

/// Barra de progreso con el gradiente de Solana y animación al cambiar de valor.
class GradientProgress extends StatelessWidget {
  final double value;
  final double height;
  final Gradient gradient;
  final Color track;
  const GradientProgress({super.key, required this.value, this.height = 5, this.gradient = solanaGradient, this.track = const Color(0x14FFFFFF)});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: track)),
          TweenAnimationBuilder<double>(
            tween: Tween(end: value.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 600),
            curve: motionCurve,
            builder: (_, v, _) => FractionallySizedBox(
              widthFactor: v,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [solPurple, Color(0xFF6E7CFF), solGreen]),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Etiqueta con contador en línea (en vez de Badge, que tapa el texto en pestañas angostas).
class CountLabel extends StatelessWidget {
  final String text;
  final int count;
  final TextStyle? style;
  const CountLabel(this.text, this.count, {super.key, this.style});
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
      ),
      if (count > 0) ...[
        const SizedBox(width: 6),
        Container(
          constraints: const BoxConstraints(minWidth: 17),
          height: 17,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: accentDeep, borderRadius: BorderRadius.circular(99)),
          child: Text(
            '$count',
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white, height: 1),
          ),
        ),
      ],
    ],
  );
}

class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const Pill(this.text, this.color, {super.key, this.icon});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: color.withValues(alpha: 0.22), width: 0.8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 4)],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: -0.05),
          ),
        ),
      ],
    ),
  );
}

/// Tarjeta con hairline, realce al pasar el puntero y leve compresión al tocar.
class HoverCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;
  final Color color;
  final Color? borderColor;
  final Gradient? gradient;
  const HoverCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.color = surface1,
    this.borderColor,
    this.gradient,
  });

  @override
  State<HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<HoverCard> {
  bool _hovered = false, _pressed = false;
  @override
  Widget build(BuildContext context) {
    final interactive = widget.onTap != null;
    final emphasized = widget.borderColor != null && widget.borderColor != borderSubtle;
    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : MouseCursor.defer,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: _pressed ? 0.985 : 1,
        duration: motionFast,
        curve: motionCurve,
        child: AnimatedContainer(
          duration: motionFast,
          curve: motionCurve,
          decoration: BoxDecoration(
            color: widget.gradient == null ? (_hovered && interactive ? surface2 : widget.color) : null,
            gradient: widget.gradient,
            borderRadius: widget.borderRadius,
            border: Border.all(
              color: emphasized ? widget.borderColor! : (_hovered && interactive ? borderStrong : borderSubtle),
              width: emphasized ? 1.3 : 1,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            borderRadius: widget.borderRadius,
            child: InkWell(
              borderRadius: widget.borderRadius,
              onTap: widget.onTap,
              onHighlightChanged: interactive ? (v) => setState(() => _pressed = v) : null,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Crisp custom Google 'G' vector mark (avoids generic g_mobiledata icon).
class GoogleGMark extends StatelessWidget {
  final double size;
  const GoogleGMark({super.key, this.size = 18});
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _GoogleGPainter());
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.42;
    final stroke = size.width * 0.18;
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    final rect = Rect.fromCircle(center: c, radius: r);
    // Red, Yellow, Green, Blue arcs
    canvas.drawArc(rect, -2.35, 1.55, false, p..color = const Color(0xFFEA4335));
    canvas.drawArc(rect, 2.35, 1.55, false, p..color = const Color(0xFFFBBC05));
    canvas.drawArc(rect, 0.78, 1.57, false, p..color = const Color(0xFF34A853));
    canvas.drawArc(rect, -0.1, 0.88, false, p..color = const Color(0xFF4285F4));
    canvas.drawLine(
      c,
      Offset(c.dx + r + stroke * 0.35, c.dy),
      Paint()
        ..color = const Color(0xFF4285F4)
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// QR real escaneable generado a partir de `data` (enlaces de invitación, Solana Pay, etc.).
class FakeQr extends StatelessWidget {
  final String data;
  final double size;
  const FakeQr(this.data, {super.key, this.size = 180});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: borderStrong),
    ),
    child: QrImageView(
      data: data,
      version: QrVersions.auto,
      size: size,
      padding: EdgeInsets.zero,
      backgroundColor: Colors.white,
      errorCorrectionLevel: QrErrorCorrectLevel.M,
      eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Color(0xFF09090D)),
      dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Color(0xFF09090D)),
    ),
  );
}

class ModalHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  const ModalHeader({super.key, required this.title, this.subtitle});
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontFamily: fontDisplay, fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -0.6),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(subtitle!, style: const TextStyle(color: textSecondary, fontSize: 14, letterSpacing: -0.1)),
            ],
          ],
        ),
      ),
      if (!isCompact(context))
        IconButton(
          tooltip: 'Cerrar',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded, color: textSecondary),
        ),
    ],
  );
}

void snack(BuildContext c, String t) => ScaffoldMessenger.of(c)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(t)));

/// Confirmación biométrica simulada (Passkey / Face ID / Huella).
Future<bool> biometric(BuildContext context, String reason) async {
  var cancelled = false;
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (c) {
      Future.delayed(const Duration(milliseconds: 1150), () {
        if (!cancelled && c.mounted) Navigator.of(c).pop(true);
      });
      return AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 6),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 950),
              builder: (_, v, _) => Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 78,
                    height: 78,
                    child: CircularProgressIndicator(value: v, color: yieldMint, backgroundColor: borderSubtle, strokeWidth: 3),
                  ),
                  Icon(v < 1 ? Icons.face_unlock_rounded : Icons.check_rounded, size: 38, color: v < 1 ? accentPrimary : yieldMint),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text('Face ID', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
            const SizedBox(height: 4),
            Text(
              reason,
              textAlign: TextAlign.center,
              style: const TextStyle(color: textSecondary, fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              cancelled = true;
              Navigator.of(c).pop(false);
            },
            child: const Text('Cancelar'),
          ),
        ],
      );
    },
  );
  return ok ?? false;
}
