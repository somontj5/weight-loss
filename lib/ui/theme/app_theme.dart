import 'package:flutter/material.dart';

/// Палитра Fitty: глубокий зелёный, тёплый кремовый фон и один акцент
/// цвета мандарина. Только плоские цвета, без градиентов.
class AppColors {
  // основной зелёный
  static const primary = Color(0xFF1E4D3B);
  static const primaryDark = Color(0xFF143628);
  static const primarySoft = Color(0xFFE3EDE5);
  static const primaryLine = Color(0xFFC3D6C9);

  // акцент
  static const accent = Color(0xFFE8683A);
  static const accentDark = Color(0xFFC8501F);
  static const accentSoft = Color(0xFFFCE9DF);

  // второстепенные
  static const mint = Color(0xFF3E8E6B);
  static const gold = Color(0xFFD9962B);
  static const danger = Color(0xFFC63D3D);
  static const dangerSoft = Color(0xFFFBE4E1);

  // нейтральные
  static const bg = Color(0xFFFAF7F0);
  static const card = Color(0xFFFFFFFF);
  static const surface = Color(0xFFF2EEE4);
  static const border = Color(0xFFE3DDCF);
  static const borderDark = Color(0xFFCFC7B4);

  static const text = Color(0xFF1B2A23);
  static const textSoft = Color(0xFF5E6B63);
}

/// Шрифты: Manrope для текста, Fraunces только для слова Fitty и заголовков.
class AppFonts {
  static const body = 'Manrope';
  static const display = 'Fraunces';

  static const List<FontVariation> displayVariations = [
    FontVariation('wght', 800),
    FontVariation('opsz', 96),
    FontVariation('SOFT', 100),
    FontVariation('WONK', 0),
  ];
}

class AppTheme {
  /// Предел масштаба системного шрифта. Люди с крупным шрифтом
  /// получают крупный текст, но не ломающуюся вёрстку.
  static const double maxTextScale = 1.6;
  static const double minTextScale = 1.0;

  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: AppColors.primary,
      onPrimary: Colors.white,
      secondary: AppColors.accent,
      surface: AppColors.bg,
      error: AppColors.danger,
    );
    const base = TextStyle(
      fontFamily: AppFonts.body,
      color: AppColors.text,
      height: 1.4,
      fontWeight: FontWeight.w500,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: AppFonts.body,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.bg,
      splashFactory: InkRipple.splashFactory,
      textTheme: const TextTheme(
        displayLarge: base,
        displayMedium: base,
        displaySmall: base,
        headlineLarge: base,
        headlineMedium: base,
        headlineSmall: base,
        titleLarge: base,
        titleMedium: base,
        titleSmall: base,
        bodyLarge: base,
        bodyMedium: base,
        bodySmall: base,
        labelLarge: base,
        labelMedium: base,
        labelSmall: base,
      ).apply(bodyColor: AppColors.text, displayColor: AppColors.text),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.bg,
        foregroundColor: AppColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AppColors.text,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size(64, 52),
          side: const BorderSide(color: AppColors.primaryLine, width: 1.5),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          minimumSize: const Size(48, 48),
          textStyle: const TextStyle(
            fontFamily: AppFonts.body,
            fontSize: 16,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        titleTextStyle: const TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AppColors.text,
        ),
        contentTextStyle: const TextStyle(
          fontFamily: AppFonts.body,
          fontSize: 16,
          height: 1.4,
          color: AppColors.text,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.card,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.border, width: 1.5),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.border, width: 1.5),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.transparent,
        elevation: 0,
        contentTextStyle: TextStyle(fontFamily: AppFonts.body),
      ),
    );
  }
}

/// Оборачивает приложение: ограничивает масштаб шрифта.
Widget clampTextScale(BuildContext context, Widget? child) {
  final mq = MediaQuery.of(context);
  final scaler = mq.textScaler.clamp(
    minScaleFactor: AppTheme.minTextScale,
    maxScaleFactor: AppTheme.maxTextScale,
  );
  return MediaQuery(
    data: mq.copyWith(textScaler: scaler),
    child: child ?? const SizedBox.shrink(),
  );
}
