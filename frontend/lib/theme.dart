import 'dart:ui';

import 'package:flutter/material.dart';

// ---------- Design System Tokens (Obsidian × Violet × Emerald) ----------

const bgCanvas = Color(0xFF09090D);
const bgShell = Color(0xFF0D0E14);
const surface1 = Color(0xFF13141C);
const surface2 = Color(0xFF1A1C26);
const surface3 = Color(0xFF232634);

const borderSubtle = Color(0x14FFFFFF);
const borderStrong = Color(0x28FFFFFF);

const textPrimary = Color(0xFFF4F5F7);
const textSecondary = Color(0xFF9CA3AF);
const textMuted = Color(0xFF6B7280);

const accentPrimary = Color(0xFF8B5CF6);
const accentDeep = Color(0xFF4C1D95);
const yieldGreen = Color(0xFF10B981);
const yieldMint = Color(0xFF34D399);
const statusWarn = Color(0xFFF59E0B);
const statusDanger = Color(0xFFEF4444);
const statusInfo = Color(0xFF38BDF8);

// Backward-compatible aliases used across screens
const purple = accentPrimary;
const green = yieldMint;
const bg = bgCanvas;
const card = surface1;

const grad = LinearGradient(colors: [accentPrimary, yieldGreen], begin: Alignment.topLeft, end: Alignment.bottomRight);

const heroCardGradient = LinearGradient(colors: [Color(0xFF1E1938), surface1], begin: Alignment.topLeft, end: Alignment.bottomRight);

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
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    colorScheme: const ColorScheme.dark(
      primary: accentPrimary,
      onPrimary: Colors.white,
      secondary: yieldGreen,
      onSecondary: bgCanvas,
      surface: bgCanvas,
      onSurface: textPrimary,
      surfaceContainerHighest: surface2,
      outline: borderStrong,
      error: statusDanger,
    ),
  );

  return base.copyWith(
    scaffoldBackgroundColor: bgCanvas,
    hoverColor: accentPrimary.withValues(alpha: 0.08),
    focusColor: accentPrimary.withValues(alpha: 0.22),
    splashColor: yieldGreen.withValues(alpha: 0.12),
    dividerColor: borderSubtle,
    textTheme: base.textTheme.apply(bodyColor: textPrimary, displayColor: textPrimary),
    cardTheme: const CardThemeData(
      color: surface1,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(16)),
        side: BorderSide(color: borderSubtle, width: 1),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: bgCanvas,
      foregroundColor: textPrimary,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(color: textPrimary, fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -0.3),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface1,
      hintStyle: const TextStyle(color: textMuted),
      helperStyle: const TextStyle(color: textSecondary, fontSize: 12),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: accentPrimary, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: statusDanger, width: 1.2),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: statusDanger, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: textPrimary,
        foregroundColor: bgCanvas,
        disabledBackgroundColor: surface3,
        disabledForegroundColor: textMuted,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, letterSpacing: -0.1),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: textPrimary,
        side: const BorderSide(color: borderStrong),
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: textPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface2,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: borderStrong),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: surface2,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Color(0x38FFFFFF),
      constraints: BoxConstraints(maxWidth: 520),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: borderSubtle),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: surface2,
      contentTextStyle: const TextStyle(color: textPrimary, fontWeight: FontWeight.w500, fontSize: 13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: borderStrong),
      ),
      behavior: SnackBarBehavior.floating,
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered) ? borderStrong : const Color(0x20FFFFFF),
      ),
      thickness: const WidgetStatePropertyAll(6),
      radius: const Radius.circular(99),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: bgShell,
      height: 64,
      indicatorColor: accentPrimary.withValues(alpha: 0.16),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? textPrimary : textMuted, size: 22),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          color: s.contains(WidgetState.selected) ? textPrimary : textMuted,
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface2,
      selectedColor: accentPrimary.withValues(alpha: 0.2),
      side: const BorderSide(color: borderSubtle),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: const TextStyle(color: textPrimary, fontSize: 12.5, fontWeight: FontWeight.w500),
    ),
    dividerTheme: const DividerThemeData(color: borderSubtle, thickness: 1, space: 1),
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

class Avatar extends StatelessWidget {
  final String emoji;
  final double size;
  final bool dim;
  final Color? ringColor;
  const Avatar(this.emoji, {super.key, this.size = 40, this.dim = false, this.ringColor});

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: dim ? 0.42 : 1,
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: surface2,
        shape: BoxShape.circle,
        border: Border.all(color: ringColor ?? borderStrong, width: ringColor != null ? 1.8 : 1),
      ),
      child: Text(emoji, style: TextStyle(fontSize: size * 0.48)),
    ),
  );
}

class GradText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  const GradText(this.text, {super.key, this.style});
  @override
  Widget build(BuildContext context) => ShaderMask(
    shaderCallback: (r) =>
        const LinearGradient(colors: [textPrimary, yieldMint], begin: Alignment.topLeft, end: Alignment.bottomRight).createShader(r),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: (style ?? const TextStyle()).copyWith(color: Colors.white),
    ),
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
      border: Border.all(color: color.withValues(alpha: 0.28), width: 1),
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
            style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()]),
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
        border: Border.all(color: _hovered && widget.onTap != null ? borderStrong : (widget.borderColor ?? borderSubtle), width: 1),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: widget.borderRadius,
        child: InkWell(borderRadius: widget.borderRadius, onTap: widget.onTap, child: widget.child),
      ),
    ),
  );
}

class HoverEmojiTile extends StatefulWidget {
  final String emoji;
  final bool selected;
  final VoidCallback onTap;
  final double size;
  const HoverEmojiTile({super.key, required this.emoji, required this.selected, required this.onTap, this.size = 46});

  @override
  State<HoverEmojiTile> createState() => _HoverEmojiTileState();
}

class _HoverEmojiTileState extends State<HoverEmojiTile> {
  bool _hovered = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: widget.size,
          height: widget.size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.selected ? accentPrimary.withValues(alpha: 0.18) : (_hovered ? surface3 : surface2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: widget.selected ? yieldMint : (_hovered ? borderStrong : borderSubtle),
              width: widget.selected ? 1.8 : 1,
            ),
          ),
          child: Text(widget.emoji, style: TextStyle(fontSize: widget.size * 0.48)),
        ),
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
            Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.3)),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(subtitle!, style: const TextStyle(color: textSecondary, fontSize: 13)),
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
                  Icon(v < 1 ? Icons.fingerprint_rounded : Icons.check_rounded, size: 38, color: v < 1 ? textPrimary : yieldMint),
                ],
              ),
            ),
            const SizedBox(height: 16),
            const Text('Verificación biométrica', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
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
