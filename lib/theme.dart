import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// One place for the look. To re-colour the whole app, change [accent].
/// Experiment: the gaiadairy.com look - Gaia navy on a warm cream page, white cards, rounded Baloo Bhai 2 type.
class Brand {
  static const Color accent = Color(0xFF2F3992); // Gaia navy, as on gaiadairy.com: buttons, links, headings
  static const Color accentDark = Color(0xFF232B73);
  static const Color accentTint = Color(0xFFF7F5E8);
  static const Color sky = Color(0xFFEFECD9);
  static const Color gaiaGreen = Color(0xFF34A853);
  static const Color veg = Color(0xFF1E8E3E); // success / delivered / savings
  static const Color danger = Color(0xFFD93025); // errors and cancelled orders
  static const Color warn = Color(0xFFB45309);
  static const Color ink = Color(0xFF2F3992); // text is navy on the website
  static const Color muted = Color(0xFF6A70A8);
  static const Color faint = Color(0xFFA2A6CC);
  static const Color line = Color(0xFFE6E2CC);
  static const Color surface = Color(0xFFEFECD9); // a shade darker than the page, for soft panels
  static const Color disc = Color(0xFFEFECD9); // the circle behind a category's photo, a shade deeper than the page
  static const Color page = Color(0xFFF7F5E8); // the website's cream
  static const Color title = Color(0xFF2F3992); // product names: the Gaia blue, as every other text (not the near-black)
  static const Color lavender = Color(0xFFF7F5E8);
  static const Color card = Color(0xFFF7F5E8);
  static const Color photo = Color(0xFFE9E9E9); // the light grey the website's product photos are shot on

  /// Corner radius used everywhere: cards, buttons, inputs, sheets.
  static const double radius = 16;

  /// The soft shadow under floating things (cart bar, sticky buttons, cards on images).
  static const List<BoxShadow> lift = [BoxShadow(color: Color(0x14111827), blurRadius: 18, offset: Offset(0, 6))];
}

/// The app's one typeface (bundled in assets/fonts): Baloo Bhai 2, as on gaiadairy.com.
const appFont = 'BalooBhai2';

/// The website's display face for section and page titles (it has no ₹ sign: never for prices).
const displayFont = 'Kamal';
TextTheme _text(TextTheme base) => base.apply(fontFamily: appFont, bodyColor: Brand.ink, displayColor: Brand.ink);

ThemeData buildTheme() {
  // two colours only, the navy and the cream: none of the lavender containers Material would make from the navy
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.accent, primary: Brand.accent, secondary: Brand.gaiaGreen, tertiary: Brand.accent, surface: Brand.page, error: Brand.danger,
    primaryContainer: Brand.page, onPrimaryContainer: Brand.ink, secondaryContainer: Brand.page, onSecondaryContainer: Brand.ink,
    tertiaryContainer: Brand.page, onTertiaryContainer: Brand.ink, surfaceTint: Brand.page, surfaceContainerLowest: Brand.page,
    surfaceContainerLow: Brand.page, surfaceContainer: Brand.page, surfaceContainerHigh: Brand.page, surfaceContainerHighest: Brand.page,
    brightness: Brightness.light,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: appFont);
  final text = _text(base.textTheme);
  final r = BorderRadius.circular(Brand.radius);
  final label = text.labelLarge!.copyWith(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: 0.1);

  return base.copyWith(
    scaffoldBackgroundColor: Brand.page,
    textTheme: text,
    primaryTextTheme: _text(base.primaryTextTheme),
    splashFactory: InkSparkle.splashFactory,
    // slide-and-fade between pages, the same on every phone
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: Brand.page,
      foregroundColor: Brand.ink,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0.6,
      shadowColor: const Color(0x22000000),
      centerTitle: false,
      titleSpacing: 4,
      systemOverlayStyle: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      titleTextStyle: text.titleLarge!.copyWith(fontSize: 19, fontWeight: FontWeight.w800, color: Brand.ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFD7DBE6),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size.fromHeight(54),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: r),
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: Brand.accent,
        minimumSize: const Size(0, 48),
        side: const BorderSide(color: Brand.line, width: 1.4),
        shape: RoundedRectangleBorder(borderRadius: r),
        textStyle: label.copyWith(fontSize: 15),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Brand.accent, textStyle: label.copyWith(fontSize: 14.5)),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: Brand.ink)),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Brand.page,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: text.bodyLarge!.copyWith(color: Brand.muted),
      floatingLabelStyle: text.bodyLarge!.copyWith(color: Brand.accent, fontWeight: FontWeight.w600),
      hintStyle: text.bodyLarge!.copyWith(color: Brand.faint),
      prefixIconColor: Brand.muted,
      border: OutlineInputBorder(borderRadius: r, borderSide: const BorderSide(color: Brand.line)),
      enabledBorder: OutlineInputBorder(borderRadius: r, borderSide: const BorderSide(color: Brand.line)),
      focusedBorder: OutlineInputBorder(borderRadius: r, borderSide: const BorderSide(color: Brand.accent, width: 1.6)),
      errorBorder: OutlineInputBorder(borderRadius: r, borderSide: const BorderSide(color: Brand.danger, width: 1.2)),
      focusedErrorBorder: OutlineInputBorder(borderRadius: r, borderSide: const BorderSide(color: Brand.danger, width: 1.6)),
    ),
    cardTheme: CardThemeData(color: Brand.card, elevation: 0, margin: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: r, side: const BorderSide(color: Brand.line))),
    dividerTheme: const DividerThemeData(color: Brand.line, thickness: 1, space: 1),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Brand.page,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Color(0xFFD6CFAE),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Brand.page,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: text.titleLarge!.copyWith(fontWeight: FontWeight.w800),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Brand.ink,
      contentTextStyle: text.bodyMedium!.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Brand.page,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      indicatorColor: Brand.accentTint,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      labelTextStyle: WidgetStateProperty.resolveWith((s) => text.labelMedium!.copyWith(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600,
            color: s.contains(WidgetState.selected) ? Brand.accent : Brand.muted,
          )),
      iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(size: 24, color: s.contains(WidgetState.selected) ? Brand.accent : Brand.muted)),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Brand.page,
      selectedColor: Brand.page,
      side: const BorderSide(color: Brand.line),
      shape: const StadiumBorder(),
      labelStyle: text.labelLarge!.copyWith(fontWeight: FontWeight.w600),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Brand.accent),
    expansionTileTheme: const ExpansionTileThemeData(shape: Border(), collapsedShape: Border()),
    listTileTheme: ListTileThemeData(iconColor: Brand.accent, titleTextStyle: text.titleMedium!.copyWith(fontWeight: FontWeight.w700, fontSize: 15.5)),
  );
}

String rupees(num n) {
  final whole = n == n.roundToDouble();
  final s = whole ? n.toStringAsFixed(0) : n.toStringAsFixed(2);
  // Indian digit grouping: 12,34,567
  final parts = s.split('.');
  var digits = parts[0];
  if (digits.length > 3) {
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final buf = <String>[];
    while (rest.length > 2) {
      buf.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) buf.insert(0, rest);
    digits = '${buf.join(',')},$last3';
  }
  return '₹$digits${parts.length > 1 ? '.${parts[1]}' : ''}';
}
