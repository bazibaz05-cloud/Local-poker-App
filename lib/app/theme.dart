import 'package:material_ui/material_ui.dart';

/// Couleurs de l'appli : tapis vert sombre, texte très contrasté.
abstract final class AppColors {
  /// Fond général (vert très sombre).
  static const background = Color(0xFF062417);

  /// Tapis de la table.
  static const felt = Color(0xFF0B5D2E);

  /// Tapis, partie claire (dégradé).
  static const feltLight = Color(0xFF13804A);

  /// Bordure de la table (bois).
  static const rail = Color(0xFF4A2C17);

  /// Accent (or) : boutons principaux, bouton du donneur.
  static const gold = Color(0xFFFFC94A);

  /// Texte principal sur fond sombre.
  static const text = Color(0xFFF7F7F2);

  /// Texte secondaire.
  static const textMuted = Color(0xFFB9C9BE);

  /// Fond des panneaux (sièges, barres).
  static const panel = Color(0xE6102A1E);

  /// Joueur couché ou absent.
  static const inactive = Color(0xFF7D8A82);

  /// Danger (se coucher, erreurs).
  static const danger = Color(0xFFE5484D);

  /// Minuteur : début (vert), milieu (orange), fin (rouge), banque (bleu).
  static const timerStart = Color(0xFF3DDC84);

  /// Voir [timerStart].
  static const timerMid = Color(0xFFFFA726);

  /// Voir [timerStart].
  static const timerEnd = Color(0xFFFF3B30);

  /// Voir [timerStart].
  static const timerBank = Color(0xFF42A5F5);

  /// Carte : fond, rouge, noir, dos.
  static const cardFace = Color(0xFFFDFDF8);

  /// Voir [cardFace].
  static const cardRed = Color(0xFFD32F2F);

  /// Voir [cardFace].
  static const cardBlack = Color(0xFF1B1B1B);

  /// Voir [cardFace].
  static const cardBack = Color(0xFF8E1B2E);
}

/// Hauteur minimale des boutons d'action (dp).
const double minActionButtonHeight = 56;

/// Thème Material 3 de l'appli.
ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.felt,
    brightness: Brightness.dark,
    primary: AppColors.gold,
    onPrimary: const Color(0xFF2A1F00),
    surface: const Color(0xFF0D2E20),
    onSurface: AppColors.text,
    error: AppColors.danger,
  );
  final base = ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.background,
    visualDensity: VisualDensity.standard,
  );
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(14),
  );
  // Fusionné avec le style du thème pour garder sa police.
  final buttonText = base.textTheme.labelLarge?.copyWith(
    fontSize: 17,
    fontWeight: FontWeight.w600,
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.text,
      centerTitle: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, minActionButtonHeight),
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, minActionButtonHeight),
        shape: buttonShape,
        foregroundColor: AppColors.text,
        side: const BorderSide(color: AppColors.textMuted),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
      filled: true,
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
