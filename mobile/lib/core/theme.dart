import 'package:flutter/material.dart';

/// Semantic colours that Material's ColorScheme doesn't cover.
@immutable
class Palette extends ThemeExtension<Palette> {
  final Color success, warning, danger, info, muted, border, subtle;

  const Palette({
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.muted,
    required this.border,
    required this.subtle,
  });

  static const light = Palette(
    success: Color(0xFF15803D),
    warning: Color(0xFFB45309),
    danger: Color(0xFFDC2626),
    info: Color(0xFF2563EB),
    muted: Color(0xFF6B7280),
    border: Color(0xFFE7E7EA),
    subtle: Color(0xFFF4F4F5),
  );

  static const dark = Palette(
    success: Color(0xFF4ADE80),
    warning: Color(0xFFFBBF24),
    danger: Color(0xFFF87171),
    info: Color(0xFF60A5FA),
    muted: Color(0xFF9CA3AF),
    border: Color(0xFF2A2A2F),
    subtle: Color(0xFF1F1F23),
  );

  @override
  Palette copyWith({
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? muted,
    Color? border,
    Color? subtle,
  }) => Palette(
    success: success ?? this.success,
    warning: warning ?? this.warning,
    danger: danger ?? this.danger,
    info: info ?? this.info,
    muted: muted ?? this.muted,
    border: border ?? this.border,
    subtle: subtle ?? this.subtle,
  );

  @override
  Palette lerp(Palette? other, double t) {
    if (other == null) return this;
    return Palette(
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      info: Color.lerp(info, other.info, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      border: Color.lerp(border, other.border, t)!,
      subtle: Color.lerp(subtle, other.subtle, t)!,
    );
  }
}

extension ThemeX on BuildContext {
  ThemeData get theme => Theme.of(this);
  ColorScheme get colors => Theme.of(this).colorScheme;
  TextTheme get text => Theme.of(this).textTheme;
  Palette get palette => Theme.of(this).extension<Palette>()!;
}

/// [bangla]: Bangla UI uses Hind Siliguri first (its Latin glyphs match), English UI uses Poppins.
/// Each falls back to the other, so mixed text such as "O+ রক্তের অনুরোধ" renders well in both.
ThemeData buildTheme(Brightness brightness, {bool bangla = false}) {
  final dark = brightness == Brightness.dark;
  final p = dark ? Palette.dark : Palette.light;
  final accent = dark ? const Color(0xFFF2545B) : const Color(0xFFD7263D);
  final background = dark ? const Color(0xFF0E0E10) : const Color(0xFFFAFAFA);
  final surface = dark ? const Color(0xFF17171A) : Colors.white;
  final onSurface = dark ? const Color(0xFFF4F4F5) : const Color(0xFF111114);
  final radius = BorderRadius.circular(14);

  final scheme = ColorScheme.fromSeed(seedColor: accent, brightness: brightness).copyWith(
    primary: accent,
    onPrimary: Colors.white,
    secondary: accent,
    surface: surface,
    onSurface: onSurface,
    onSurfaceVariant: p.muted,
    outline: p.border,
    outlineVariant: p.border,
    surfaceContainerLowest: surface,
    surfaceContainerLow: surface,
    surfaceContainer: p.subtle,
    surfaceContainerHigh: p.subtle,
    surfaceContainerHighest: p.subtle,
    error: p.danger,
  );

  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: c, width: w),
  );

  // Explicit styles in component themes replace (not merge with) the text theme, so they need the family too.
  final family = bangla ? 'HindSiliguri' : 'Poppins';
  final fallback = bangla ? const ['Poppins'] : const ['HindSiliguri'];
  TextStyle font({Color? color, double? fontSize, FontWeight? fontWeight}) => TextStyle(
    fontFamily: family,
    fontFamilyFallback: fallback,
    color: color,
    fontSize: fontSize,
    fontWeight: fontWeight,
  );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    fontFamily: family,
    fontFamilyFallback: fallback,
  );
  final textTheme = base.textTheme
      .apply(bodyColor: onSurface, displayColor: onSurface)
      .copyWith(
        headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.5),
        headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.3),
        titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      );

  return base.copyWith(
    scaffoldBackgroundColor: background,
    canvasColor: background,
    textTheme: textTheme,
    extensions: [p],
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: onSurface),
    ),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.border),
      ),
    ),
    dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(p.border),
      enabledBorder: border(p.border),
      focusedBorder: border(accent, 1.5),
      errorBorder: border(p.danger),
      focusedErrorBorder: border(p.danger, 1.5),
      labelStyle: font(color: p.muted),
      hintStyle: font(color: p.muted),
      prefixIconColor: p.muted,
      suffixIconColor: p.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: font(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 52),
        foregroundColor: onSurface,
        side: BorderSide(color: p.border),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: font(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: font(fontWeight: FontWeight.w600)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        side: WidgetStatePropertyAll(BorderSide(color: p.border)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? accent.withValues(alpha: .12) : surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? accent : onSurface),
        textStyle: WidgetStatePropertyAll(font(fontWeight: FontWeight.w600)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      selectedColor: accent.withValues(alpha: .12),
      side: BorderSide(color: p.border),
      shape: const StadiumBorder(),
      showCheckmark: false,
      labelStyle: font(color: onSurface, fontWeight: FontWeight.w500),
      secondaryLabelStyle: font(color: accent, fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: accent.withValues(alpha: .12),
      elevation: 0,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => font(
          fontSize: 12,
          fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? onSurface : p.muted,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accent : p.muted),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: accent,
      foregroundColor: Colors.white,
      elevation: 2,
      highlightElevation: 2,
      shape: RoundedRectangleBorder(borderRadius: radius),
    ),
    listTileTheme: ListTileThemeData(iconColor: p.muted, contentPadding: const EdgeInsets.symmetric(horizontal: 16)),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: p.border,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: p.border),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: accent, linearTrackColor: p.subtle),
    badgeTheme: BadgeThemeData(backgroundColor: accent, textColor: Colors.white),
  );
}
