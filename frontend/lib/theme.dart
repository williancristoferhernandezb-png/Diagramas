import 'dart:ui';

import 'package:flutter/material.dart';

// ---------- Design System Tokens (iOS dark, system colors) ----------

const bgCanvas = Color(0xFF000000); // systemBackground
const bgShell = Color(0xFF0B0B0C);
const surface1 = Color(0xFF1C1C1E); // secondarySystemBackground
const surface2 = Color(0xFF2C2C2E); // tertiarySystemBackground
const surface3 = Color(0xFF3A3A3C);

const borderSubtle = Color(0x1FFFFFFF); // separator (hairline)
const borderStrong = Color(0x33FFFFFF);

const textPrimary = Color(0xFFFFFFFF);
const textSecondary = Color(0x99EBEBF5); // secondaryLabel
const textMuted = Color(0x4DEBEBF5); // tertiaryLabel

const accentPrimary = Color(0xFF0A84FF); // systemBlue
const accentDeep = Color(0xFF0040DD);
const yieldGreen = Color(0xFF30D158); // systemGreen
const yieldMint = Color(0xFF30D158);
const statusWarn = Color(0xFFFF9F0A); // systemOrange
const statusDanger = Color(0xFFFF453A); // systemRed
const statusInfo = Color(0xFF64D2FF); // systemTeal
const systemIndigo = Color(0xFF5E5CE6);
const systemPink = Color(0xFFFF375F);
const systemPurple = Color(0xFFBF5AF2);
const systemYellow = Color(0xFFFFD60A);

// Backward-compatible aliases used across screens
const purple = accentPrimary;
const green = yieldMint;
const bg = bgCanvas;
const card = surface1;

const grad = LinearGradient(colors: [accentPrimary, systemIndigo], begin: Alignment.topLeft, end: Alignment.bottomRight);

// Tarjetas planas como en iOS: sin degradados llamativos
const heroCardGradient = LinearGradient(colors: [surface1, surface1]);

const tabularStyle = TextStyle(fontFeatures: [FontFeature.tabularFigures()]);
const monoStyle = TextStyle(fontFamily: 'monospace', fontFeatures: [FontFeature.tabularFigures()]);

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
    // en iOS/macOS usa la fuente del sistema (SF Pro); en el resto, la de la plataforma
    colorScheme: ColorScheme.dark(
      primary: accentPrimary,
      onPrimary: Colors.white,
      secondary: yieldGreen,
      onSecondary: Colors.black,
      surface: bgCanvas,
      onSurface: textPrimary,
      surfaceContainerHighest: surface2,
      outline: borderStrong,
      error: statusDanger,
    ),
  );
  // familia de la plataforma (SF Pro en iOS) también en botones, chips y barras
  final ff = base.textTheme.bodyMedium!;
  final shape12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

  return base.copyWith(
    scaffoldBackgroundColor: bgCanvas,
    splashFactory: NoSplash.splashFactory, // iOS resalta, no hace ripple
    highlightColor: Colors.white.withValues(alpha: 0.06),
    hoverColor: Colors.white.withValues(alpha: 0.04),
    focusColor: accentPrimary.withValues(alpha: 0.22),
    splashColor: Colors.transparent,
    dividerColor: borderSubtle,
    textTheme: base.textTheme
        .apply(bodyColor: textPrimary, displayColor: textPrimary)
        .copyWith(
          bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 17, letterSpacing: -0.4),
          bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 15, letterSpacing: -0.2),
          titleMedium: base.textTheme.titleMedium?.copyWith(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.4),
        ),
    cardTheme: CardThemeData(
      color: surface1,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(14))),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: textSecondary,
      titleTextStyle: ff.copyWith(fontSize: 16, color: textPrimary, letterSpacing: -0.3),
      subtitleTextStyle: ff.copyWith(fontSize: 13, color: textSecondary, letterSpacing: -0.1),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: bgCanvas,
      foregroundColor: accentPrimary,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: true,
      iconTheme: IconThemeData(color: accentPrimary),
      actionsIconTheme: IconThemeData(color: accentPrimary),
      titleTextStyle: ff.copyWith(color: textPrimary, fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.4),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface2,
      hintStyle: ff.copyWith(color: textMuted),
      helperStyle: ff.copyWith(color: textSecondary, fontSize: 12),
      prefixIconColor: textSecondary,
      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: accentPrimary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: statusDanger, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: statusDanger, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accentPrimary,
        foregroundColor: Colors.white,
        disabledBackgroundColor: surface2,
        disabledForegroundColor: textMuted,
        minimumSize: Size(48, 50),
        elevation: 0,
        shape: shape12,
        textStyle: ff.copyWith(fontWeight: FontWeight.w600, fontSize: 17, letterSpacing: -0.4),
      ),
    ),
    // botón "gris" de iOS: relleno tenue, sin borde
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: accentPrimary,
        backgroundColor: surface1,
        side: BorderSide.none,
        minimumSize: Size(48, 50),
        shape: shape12,
        textStyle: ff.copyWith(fontWeight: FontWeight.w600, fontSize: 16, letterSpacing: -0.3),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accentPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: ff.copyWith(fontWeight: FontWeight.w500, fontSize: 15, letterSpacing: -0.2),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: accentPrimary)),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accentPrimary,
      foregroundColor: Colors.white,
      elevation: 0,
      highlightElevation: 0,
      shape: StadiumBorder(),
      extendedTextStyle: ff.copyWith(fontWeight: FontWeight.w600, fontSize: 16, letterSpacing: -0.3),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface2,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titleTextStyle: ff.copyWith(fontSize: 17, fontWeight: FontWeight.w600, color: textPrimary, letterSpacing: -0.4),
      contentTextStyle: ff.copyWith(fontSize: 14, color: textSecondary, height: 1.35),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface1,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Color(0x4DEBEBF5),
      dragHandleSize: Size(36, 5),
      constraints: BoxConstraints(maxWidth: 520),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: surface2,
      contentTextStyle: ff.copyWith(color: textPrimary, fontWeight: FontWeight.w500, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 0,
      behavior: SnackBarBehavior.floating,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) => states.contains(WidgetState.hovered) ? borderStrong : Color(0x20FFFFFF)),
      thickness: WidgetStatePropertyAll(5),
      radius: Radius.circular(99),
    ),
    // tab bar de iOS: sin indicador, ícono y etiqueta en azul cuando está activo
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Color(0xF2121214),
      height: 60,
      elevation: 0,
      indicatorColor: Colors.transparent,
      overlayColor: WidgetStatePropertyAll(Colors.transparent),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accentPrimary : Color(0xFF8E8E93), size: 25),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => ff.copyWith(
          color: s.contains(WidgetState.selected) ? accentPrimary : Color(0xFF8E8E93),
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(backgroundColor: bgShell, indicatorColor: Color(0x290A84FF)),
    chipTheme: ChipThemeData(
      showCheckmark: false,
      backgroundColor: surface1,
      selectedColor: accentPrimary,
      secondarySelectedColor: accentPrimary,
      side: BorderSide.none,
      shape: StadiumBorder(),
      labelStyle: ff.copyWith(color: textPrimary, fontSize: 13, fontWeight: FontWeight.w500, letterSpacing: -0.1),
      padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? yieldGreen : surface3),
      trackOutlineColor: WidgetStatePropertyAll(Colors.transparent),
      thumbIcon: WidgetStatePropertyAll(null),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: accentPrimary,
      inactiveTrackColor: surface3,
      thumbColor: Colors.white,
      overlayColor: Colors.white.withValues(alpha: 0.08),
      trackHeight: 4,
      tickMarkShape: SliderTickMarkShape.noTickMark,
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 13, elevation: 3, pressedElevation: 4),
      showValueIndicator: ShowValueIndicator.never,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? surface3 : surface1),
        foregroundColor: WidgetStatePropertyAll(textPrimary),
        side: WidgetStatePropertyAll(BorderSide(color: surface1, width: 2)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
        textStyle: WidgetStatePropertyAll(ff.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      labelStyle: ff.copyWith(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: -0.2),
      unselectedLabelStyle: ff.copyWith(fontSize: 14, fontWeight: FontWeight.w500, letterSpacing: -0.2),
      overlayColor: WidgetStatePropertyAll(Colors.transparent),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accentPrimary, linearTrackColor: surface3),
    checkboxTheme: CheckboxThemeData(
      shape: CircleBorder(),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accentPrimary : Colors.transparent),
      side: BorderSide(color: textMuted, width: 1.5),
    ),
    radioTheme: RadioThemeData(fillColor: WidgetStatePropertyAll(accentPrimary)),
    dividerTheme: DividerThemeData(color: borderSubtle, thickness: 0.5, space: 1),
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
Future<T?> showAdaptiveModal<T>(
  BuildContext context, {
  required Widget Function(BuildContext dialogContext) builder,
  double maxWidth = 480,
}) {
  if (isCompact(context)) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (c) =>
          SingleChildScrollView(padding: EdgeInsets.fromLTRB(20, 4, 20, 24 + MediaQuery.of(c).viewInsets.bottom), child: builder(c)),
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

const _avatarColors = [accentPrimary, yieldGreen, statusWarn, systemPink, systemIndigo, statusInfo, systemPurple];

/// Avatar con iniciales (sin emojis). El color sale del nombre, así es estable entre pantallas.
class Avatar extends StatelessWidget {
  final String name;
  final double size;
  final bool dim;
  final Color? ringColor;
  const Avatar(this.name, {super.key, this.size = 40, this.dim = false, this.ringColor});

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.length == 1 ? parts.first.substring(0, 1) : parts.first[0] + parts[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = _avatarColors[name.codeUnits.fold(0, (a, b) => a + b) % _avatarColors.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: dim ? [surface2, surface2] : [Color.lerp(c, Colors.white, 0.12)!, Color.lerp(c, Colors.black, 0.25)!],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        border: ringColor != null ? Border.all(color: bgCanvas, width: size > 26 ? 2 : 1) : null,
        boxShadow: ringColor != null ? [BoxShadow(color: ringColor!, spreadRadius: size > 26 ? 1.5 : 1)] : null,
      ),
      child: Text(
        initials,
        style: TextStyle(
          fontSize: size * (initials.length > 1 ? 0.36 : 0.42),
          fontWeight: FontWeight.w600,
          color: dim ? textSecondary : Colors.white,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}

/// Tipos de plan con su ícono y color de sistema (reemplazan los emojis de los botes).
const groupKinds = <String, (String, IconData, Color)>{
  'viaje': ('Viaje', Icons.flight_rounded, accentPrimary),
  'cena': ('Cena', Icons.restaurant_rounded, statusWarn),
  'cumple': ('Cumple', Icons.cake_rounded, systemPink),
  'casa': ('Casa', Icons.home_rounded, yieldGreen),
  'fiesta': ('Fiesta', Icons.celebration_rounded, systemPurple),
  'escapada': ('Escapada', Icons.landscape_rounded, statusInfo),
};

/// Ícono del bote en un cuadrado redondeado con color sólido, como los íconos de Ajustes de iOS.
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
        borderRadius: BorderRadius.circular(size * 0.26),
        gradient: LinearGradient(
          colors: [Color.lerp(color, Colors.white, 0.1)!, Color.lerp(color, Colors.black, 0.2)!],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.54),
    );
  }
}

class GradText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  const GradText(this.text, {super.key, this.style});
  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: (style ?? const TextStyle()).copyWith(color: textPrimary),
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
          constraints: const BoxConstraints(minWidth: 18),
          height: 18,
          padding: const EdgeInsets.symmetric(horizontal: 5),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: statusDanger, borderRadius: BorderRadius.circular(99)),
          child: Text(
            '$count',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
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
    decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(99)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[Icon(icon, size: 12, color: color), const SizedBox(width: 4)],
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.1,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    ),
  );
}

class HoverCard extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final BorderRadius borderRadius;
  final Color color;
  final Color? borderColor;
  const HoverCard({
    super.key,
    required this.child,
    this.onTap,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.color = surface1,
    this.borderColor,
  });

  @override
  State<HoverCard> createState() => _HoverCardState();
}

class _HoverCardState extends State<HoverCard> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: widget.onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: _hovered && widget.onTap != null ? surface2 : widget.color,
        borderRadius: widget.borderRadius,
        border: widget.borderColor != null && widget.borderColor != borderSubtle
            ? Border.all(color: widget.borderColor!, width: 1.5)
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: widget.borderRadius,
        child: InkWell(borderRadius: widget.borderRadius, onTap: widget.onTap, child: widget.child),
      ),
    ),
  );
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

/// QR decorativo generado a partir de un texto (demo visual).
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
    child: CustomPaint(size: Size.square(size), painter: _QrPainter(data.hashCode)),
  );
}

class _QrPainter extends CustomPainter {
  final int seed;
  _QrPainter(this.seed);
  @override
  void paint(Canvas c, Size s) {
    const n = 25;
    final cell = s.width / n, p = Paint()..color = const Color(0xFF09090D);
    var x = seed & 0x7fffffff;
    bool finder(int i, int j) => (i < 7 && j < 7) || (i >= n - 7 && j < 7) || (i < 7 && j >= n - 7);
    for (var i = 0; i < n; i++) {
      for (var j = 0; j < n; j++) {
        x = (x * 1103515245 + 12345) & 0x7fffffff;
        if (!finder(i, j) && x % 2 == 0) c.drawRect(Rect.fromLTWH(i * cell, j * cell, cell, cell), p);
      }
    }
    for (final o in [Offset.zero, Offset((n - 7) * cell, 0), Offset(0, (n - 7) * cell)]) {
      c.drawRect(o & Size.square(7 * cell), p);
      c.drawRect((o + Offset(cell, cell)) & Size.square(5 * cell), Paint()..color = Colors.white);
      c.drawRect((o + Offset(2 * cell, 2 * cell)) & Size.square(3 * cell), p);
    }
  }

  @override
  bool shouldRepaint(_QrPainter o) => o.seed != seed;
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
            Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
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
