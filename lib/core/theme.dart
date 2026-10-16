import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// YoldashMoto design system — mirrors "Yoldaş Moto Demo.html".
///
/// - Neutral grey page, white surfaces with hairline borders.
/// - Amber = action, red = emergency only, blue = tow, green = ok/free.
/// - Rubik for text, Oswald (uppercase) for headlines, prices, distances.
class YmFonts {
  static const body = 'Rubik';
  static const display = 'Oswald';
}

/// Static brand colors (light values). Prefer `context.ym` in widgets so
/// dark mode picks the tuned variants.
class YmColors {
  static const accent = Color(0xFFE8A10C);
  static const onAccent = Color(0xFF1B1400);
  static const sos = Color(0xFFD7261E);
  static const ok = Color(0xFF1E8E5A);
  static const blue = Color(0xFF2F6FE4);
  static const warn = Color(0xFFD98A00);
  static const info = blue;
  static const welcomeBg = Color(0xFF15181C);
  static const welcomeText = Color(0xFFEEEDE8);
  static const welcomeMuted = Color(0xFFC9CED6);
  static const welcomeLine = Color(0xFF4A515B);
  static const amberBright = Color(0xFFF2B33A);
}

class YmSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
  static const double page = 16;
}

class YmRadii {
  static const double sm = 10;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 22;
}

@immutable
class YmPalette extends ThemeExtension<YmPalette> {
  final Color bg, surface, ink, muted, line, soft;
  final Color accent, onAccent, sos, onSos, ok, blue, scrim;
  const YmPalette({
    required this.bg,
    required this.surface,
    required this.ink,
    required this.muted,
    required this.line,
    required this.soft,
    required this.accent,
    required this.onAccent,
    required this.sos,
    required this.onSos,
    required this.ok,
    required this.blue,
    required this.scrim,
  });

  static const light = YmPalette(
    bg: Color(0xFFECEEF0),
    surface: Color(0xFFFFFFFF),
    ink: Color(0xFF16191D),
    muted: Color(0xFF5D6570),
    line: Color(0xFFD5D9DE),
    soft: Color(0xFFF4F5F6),
    accent: Color(0xFFE8A10C),
    onAccent: Color(0xFF1B1400),
    sos: Color(0xFFD7261E),
    onSos: Colors.white,
    ok: Color(0xFF1E8E5A),
    blue: Color(0xFF2F6FE4),
    scrim: Color(0x800A0C0E),
  );
  static const dark = YmPalette(
    bg: Color(0xFF121417),
    surface: Color(0xFF1B1F24),
    ink: Color(0xFFECEEF0),
    muted: Color(0xFF98A1AC),
    line: Color(0xFF2C323A),
    soft: Color(0xFF22272D),
    accent: Color(0xFFF2B33A),
    onAccent: Color(0xFF1B1400),
    sos: Color(0xFFFF4A3D),
    onSos: Colors.white,
    ok: Color(0xFF3BC07F),
    blue: Color(0xFF5B93FF),
    scrim: Color(0x9E000000),
  );

  // Legacy aliases used across screens.
  Color get raised => surface;
  Color get high => soft;
  Color get text => ink;

  @override
  YmPalette copyWith() => this;

  @override
  YmPalette lerp(YmPalette? o, double t) {
    if (o == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return YmPalette(
      bg: c(bg, o.bg),
      surface: c(surface, o.surface),
      ink: c(ink, o.ink),
      muted: c(muted, o.muted),
      line: c(line, o.line),
      soft: c(soft, o.soft),
      accent: c(accent, o.accent),
      onAccent: c(onAccent, o.onAccent),
      sos: c(sos, o.sos),
      onSos: c(onSos, o.onSos),
      ok: c(ok, o.ok),
      blue: c(blue, o.blue),
      scrim: c(scrim, o.scrim),
    );
  }
}

class YmTheme {
  static ThemeData get dark => _build(Brightness.dark, YmPalette.dark);
  static ThemeData get light => _build(Brightness.light, YmPalette.light);

  static TextTheme _text(YmPalette p) {
    TextStyle b(double size, FontWeight w, {Color? color, double? h, double ls = 0}) => TextStyle(
        fontFamily: YmFonts.body, fontFamilyFallback: const [YmFonts.display], fontSize: size, fontWeight: w, color: color ?? p.ink, height: h, letterSpacing: ls);
    TextStyle d(double size, {double h = 1.05, double ls = .3}) => TextStyle(
        fontFamily: YmFonts.display, fontSize: size, fontWeight: FontWeight.w700, color: p.ink, height: h, letterSpacing: ls);
    return TextTheme(
      displayLarge: d(64, h: .95, ls: 1),
      displayMedium: d(44, h: 1),
      displaySmall: d(30),
      headlineMedium: b(22, FontWeight.w800, h: 1.2),
      headlineSmall: b(22, FontWeight.w800, h: 1.2),
      titleLarge: b(16.5, FontWeight.w700),
      titleMedium: b(15, FontWeight.w700),
      titleSmall: b(14, FontWeight.w700),
      bodyLarge: b(15, FontWeight.w400, h: 1.4),
      bodyMedium: b(14.5, FontWeight.w400, h: 1.4),
      bodySmall: b(13, FontWeight.w400, color: p.muted, h: 1.35),
      labelLarge: b(15, FontWeight.w700),
      labelMedium: b(11.5, FontWeight.w700, color: p.muted, ls: 1),
      labelSmall: b(11.5, FontWeight.w700, color: p.muted, ls: 1),
    );
  }

  static ThemeData _build(Brightness br, YmPalette p) {
    final isDark = br == Brightness.dark;
    final scheme = ColorScheme(
      brightness: br,
      primary: p.accent,
      onPrimary: p.onAccent,
      secondary: p.ink,
      onSecondary: p.surface,
      secondaryContainer: p.soft,
      onSecondaryContainer: p.ink,
      error: p.sos,
      onError: p.onSos,
      surface: p.surface,
      onSurface: p.ink,
      surfaceContainerLowest: p.bg,
      surfaceContainerLow: p.surface,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.soft,
      surfaceContainerHighest: p.soft,
      onSurfaceVariant: p.muted,
      outline: p.line,
      outlineVariant: p.line,
      inverseSurface: p.ink,
      onInverseSurface: p.surface,
    );
    final text = _text(p);
    final r12 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(YmRadii.md));
    const btn = TextStyle(fontFamily: YmFonts.body, fontSize: 15, fontWeight: FontWeight.w700);

    OutlineInputBorder border(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(YmRadii.md), borderSide: BorderSide(color: c, width: w));

    return ThemeData(
      useMaterial3: true,
      brightness: br,
      fontFamily: YmFonts.body,
      colorScheme: scheme,
      extensions: [p],
      scaffoldBackgroundColor: p.bg,
      canvasColor: p.bg,
      textTheme: text,
      splashFactory: InkSparkle.splashFactory,
      dividerColor: p.line,
      iconTheme: IconThemeData(color: p.ink, size: 22),
      appBarTheme: AppBarTheme(
        backgroundColor: p.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: p.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: 0,
        titleTextStyle: TextStyle(fontFamily: YmFonts.display, fontSize: 21, fontWeight: FontWeight.w700, color: p.ink, letterSpacing: .4),
        systemOverlayStyle: isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YmRadii.lg), side: BorderSide(color: p.line)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: r12,
          textStyle: btn,
          elevation: 0,
          backgroundColor: p.ink,
          foregroundColor: p.surface,
          disabledBackgroundColor: p.ink.withValues(alpha: .45),
          disabledForegroundColor: p.surface,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: r12,
          textStyle: btn,
          foregroundColor: p.ink,
          side: BorderSide(color: p.line, width: 1.5),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(minimumSize: const Size(44, 44), textStyle: btn, foregroundColor: p.ink, shape: r12),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: p.ink)),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.soft,
        hintStyle: TextStyle(color: p.muted, fontSize: 15, fontFamily: YmFonts.body),
        prefixIconColor: p.muted,
        suffixIconColor: p.muted,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: border(p.line),
        enabledBorder: border(p.line),
        disabledBorder: border(p.line),
        focusedBorder: border(p.accent, 2),
        errorBorder: border(p.sos),
        focusedErrorBorder: border(p.sos, 2),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: p.surface,
        modalBarrierColor: p.scrim,
        elevation: 0,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(YmRadii.xl))),
        showDragHandle: false,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: text.headlineSmall,
        contentTextStyle: text.bodyMedium?.copyWith(color: p.muted),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YmRadii.xl)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.ink,
        contentTextStyle: TextStyle(color: p.surface, fontSize: 14, fontWeight: FontWeight.w600, fontFamily: YmFonts.body),
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      dividerTheme: DividerThemeData(color: p.line, thickness: 1, space: 1),
      listTileTheme: ListTileThemeData(iconColor: p.ink, titleTextStyle: text.bodyLarge, subtitleTextStyle: text.bodySmall),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.onAccent : p.muted),
        trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : p.soft),
        trackOutlineColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.transparent : p.line),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? p.accent : Colors.transparent),
        checkColor: WidgetStateProperty.all(p.onAccent),
        side: BorderSide(color: p.line, width: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: p.accent, linearTrackColor: p.line, circularTrackColor: Colors.transparent),
      textSelectionTheme: TextSelectionThemeData(cursorColor: p.accent, selectionColor: p.accent.withValues(alpha: .3), selectionHandleColor: p.accent),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surface,
        surfaceTintColor: Colors.transparent,
        textStyle: text.bodyMedium,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(YmRadii.md), side: BorderSide(color: p.line)),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      }),
    );
  }
}

extension YmContext on BuildContext {
  YmPalette get ym => Theme.of(this).extension<YmPalette>() ?? YmPalette.light;
  Color get muted => ym.muted;
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  TextTheme get text => Theme.of(this).textTheme;
}

/// Display style (Oswald) for prices, distances, ETAs, big numbers.
TextStyle ymDisplay(BuildContext c, double size, {Color? color, FontWeight w = FontWeight.w700}) => TextStyle(
    fontFamily: YmFonts.display,
    fontSize: size,
    fontWeight: w,
    height: 1.05,
    color: color ?? c.ym.ink,
    fontFeatures: const [FontFeature.tabularFigures()]);
