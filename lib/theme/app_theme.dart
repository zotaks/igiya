import 'package:flutter/material.dart';

export 'app_look.dart';

/// iGiya colors (same palette as the Figma "UI iGiya" redesign), in a light and a dark look.
///
/// The bright colors of buttons and cards (yellow, teal, pink, purple …) are the same in both looks. The page,
/// card and text colors, the soft tints (…Light) and the deep text colors (…Dark, …Ink) change with
/// Settings → Look (Light / Dark / Device setting): read them while building, never keep them in a const.
class AppColors {
  AppColors._();

  /// The dark look is on (set by AppSettings; the app rebuilds every page when it changes).
  static bool dark = false;

  static Color _p(int light, int night) => Color(dark ? night : light);

  // ---- page, cards and text
  static Color get background => _p(0xFFFBFAFF, 0xFF15132A);
  static Color get card => _p(0xFFFFFFFF, 0xFF242040);
  static Color get ink => _p(0xFF2D2A4A, 0xFFF3F0FF);
  static Color get muted => _p(0xFF5E5A7A, 0xFFBDB7DA);
  static Color get line => _p(0xFFE5DDED, 0xFF3B365C);
  static Color get soft => _p(0xFFF1ECF7, 0xFF2E2A4C);
  static Color get field => _p(0xFFFFFFFF, 0xFF2B2747);
  static Color get hint => _p(0xFF8F8AA6, 0xFF9A94BA);

  /// Dark text on a yellow or other bright fill (both looks).
  static const onBright = Color(0xFF2D2A4A);

  // ---- bright colors (both looks)
  static const yellow = Color(0xFFFFC93C);
  static const yellowDark = Color(0xFFE0A800);
  static const teal = Color(0xFF138A7E);
  static const pink = Color(0xFFD94570);
  static const purple = Color(0xFF725094);
  static const orange = Color(0xFFE06A1B);
  static const green = Color(0xFF2E8B47);
  static const red = Color(0xFFE5394B);
  static const medium = Color(0xFFC2560F);
  static const hard = Color(0xFFB8325A);
  static const blue = Color(0xFF4C8DFF);
  static const aqua = Color(0xFF22B8A7);
  static const yellowArrow = Color(0xFFB88300);

  // ---- deep colors: the bottom edge of bright buttons, and text on the soft tints (lighter in the dark look)
  static Color get yellowInk => _p(0xFF8A6100, 0xFFFFD866);
  static Color get tealDark => _p(0xFF0C635A, 0xFF7FDCCF);
  static Color get pinkDark => _p(0xFFA62E52, 0xFFFF9DB8);
  static Color get purpleDark => _p(0xFF513469, 0xFFD3BEF5);
  static Color get orangeDark => _p(0xFFA84C10, 0xFFFFB27A);
  static Color get greenDark => _p(0xFF1F6B35, 0xFF94DEA8);
  static Color get redDark => _p(0xFFA3192B, 0xFFFF9EA8);
  static Color get mediumDark => _p(0xFF8F3E0A, 0xFFFFB27A);
  static Color get hardDark => _p(0xFF8A2443, 0xFFFF9DB8);
  static Color get blueInk => _p(0xFF2F5FC4, 0xFFAECBFF);
  static Color get feedbackOrangeInk => _p(0xFF8A4B00, 0xFFFFC27A);

  // ---- soft tints behind text and pictures (deep tinted surfaces in the dark look)
  static Color get tealLight => _p(0xFFD5F3EF, 0xFF173F3C);
  static Color get purpleLight => _p(0xFFE6E0FF, 0xFF332B58);
  static Color get orangeLight => _p(0xFFFFE8D6, 0xFF432D1F);
  static Color get greenLight => _p(0xFFDFF5E5, 0xFF1D3D2A);
  static Color get redLight => _p(0xFFFDE7E9, 0xFF47222B);
  static Color get hardLight => _p(0xFFFDE3EA, 0xFF45223A);
  static Color get pinkLight => _p(0xFFFFE3EA, 0xFF45223A);
  static Color get pinkHalo => _p(0xFFFFD3DF, 0xFF5C2B48);
  static Color get blueLight => _p(0xFFDDE8FF, 0xFF1F2E50);
  static Color get yellowLight => _p(0xFFFFF4CC, 0xFF3D3420);
  static Color get cream => _p(0xFFFDF1CC, 0xFF3D3420);

  // Locked levels / topics
  static Color get lockedFill => _p(0xFFE7E3F0, 0xFF2D2943);
  static Color get lockedEdge => _p(0xFFC8C2D8, 0xFF4A4568);

  /// Logo letters: i G i y a
  static const logo = [Color(0xFFFF8A3D), Color(0xFF22B8A7), Color(0xFFFF6F91), Color(0xFF7B61FF), Color(0xFF4CC46A)];

  /// Soft circle colors behind topic pictures and progress bars.
  static List<Color> get topicBackgrounds => dark
      ? const [
          Color(0xFF3D3420), Color(0xFF45223A), Color(0xFF332B58), Color(0xFF1D3D2A),
          Color(0xFF1F2E50), Color(0xFF432D1F), Color(0xFF173F3C),
        ]
      : const [
          Color(0xFFFDF1CC), Color(0xFFFFE3EA), Color(0xFFE6E0FF), Color(0xFFDFF5E5),
          Color(0xFFDDE8FF), Color(0xFFFFE8D6), Color(0xFFD5F3EF),
        ];
  static const topicBars = [
    Color(0xFFD9A066), Color(0xFFFF6F91), Color(0xFF7B61FF), Color(0xFF4CC46A),
    Color(0xFF4C8DFF), Color(0xFFFF8A3D), Color(0xFF22B8A7),
  ];

  /// A white surface in the light look is a dark card in the dark look (cards, chips, dialogs).
  static Color surface(Color c) => dark && c == Colors.white ? card : c;

  /// The 3D bottom edge under a [fill]: in the dark look a deep color is light (it is meant for text), so the edge
  /// becomes a darker shade of the fill instead.
  static Color edgeOf(Color fill, Color edge) {
    if (!dark) return edge;
    final f = surface(fill);
    return edge.computeLuminance() > f.computeLuminance() ? Color.lerp(f, Colors.black, 0.38)! : edge;
  }

  /// Readable text on [fill]: dark ink on bright fills, white on the others.
  static Color textOn(Color fill) => surface(fill).computeLuminance() > 0.42 ? onBright : (dark ? ink : Colors.white);
}

/// Text styles. Fredoka for big friendly titles, Nunito for everything else.
class AppText {
  AppText._();

  static TextStyle display(double size, {Color? color, FontWeight weight = FontWeight.w700}) =>
      TextStyle(fontFamily: 'Fredoka', fontSize: size, fontWeight: weight, color: color ?? AppColors.ink, height: 1.1);

  static TextStyle body(double size, {Color? color, FontWeight weight = FontWeight.w700}) =>
      TextStyle(fontFamily: 'Nunito', fontSize: size, fontWeight: weight, color: color ?? AppColors.ink, height: 1.35);
}

/// Page change without the slide (Settings → Animations off).
class _NoTransition extends PageTransitionsBuilder {
  const _NoTransition();

  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation,
          Animation<double> secondaryAnimation, Widget child) =>
      child;
}

ThemeData buildAppTheme({bool animations = true}) {
  final dark = AppColors.dark;
  final base = ThemeData(
    useMaterial3: true,
    brightness: dark ? Brightness.dark : Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.purple,
      brightness: dark ? Brightness.dark : Brightness.light,
      surface: AppColors.background,
      onSurface: AppColors.ink,
    ),
    scaffoldBackgroundColor: AppColors.background,
    fontFamily: 'Nunito',
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(bodyColor: AppColors.ink, displayColor: AppColors.ink, fontFamily: 'Nunito'),
    dialogTheme: DialogThemeData(backgroundColor: AppColors.card),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: AppColors.card),
    cardTheme: CardThemeData(color: AppColors.card),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    pageTransitionsTheme: animations
        ? base.pageTransitionsTheme
        : PageTransitionsTheme(builders: {for (final p in TargetPlatform.values) p: const _NoTransition()}),
  );
}
