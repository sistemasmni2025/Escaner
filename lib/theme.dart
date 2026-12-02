import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

// Colores de la plataforma web; forma de app nativa (Material 3).
const tinta = Color(0xFF0F1E3D); // navy: texto
const azul = Color(0xFF27509B); // primario
const azulHondo = Color(0xFF1B3C7D);
const amarillo = Color(0xFFFCE500); // placas, CTA, pendientes
const panel = Color(0xFFF3F5F9); // fondo
const linea = Color(0xFFE1E6EE); // divisores
const verde = Color(0xFF1E9E5A);
const ambar = Color(0xFFF2A900);
const rojo = Color(0xFFE32323);
const gris = Color(0xFF5B6475); // texto secundario (contraste AA)

const radioTarjeta = 20.0;

/// Sombra equivalente a elevación 1 (barata: radio de difuminado chico).
const sombra = [BoxShadow(color: Color(0x22000000), blurRadius: 3, offset: Offset(0, 1))];

/// Saira Condensed para números, medidas, folios y placas.
TextStyle cond(double size, {Color color = tinta, FontWeight weight = FontWeight.w800, double? height, double? spacing}) =>
    GoogleFonts.sairaCondensed(fontSize: size, color: color, fontWeight: weight, height: height, letterSpacing: spacing);

/// Barra de estado azul con íconos claros (la app va de borde a borde).
const estiloBarras = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.light,
  statusBarBrightness: Brightness.dark,
  systemNavigationBarColor: Colors.white,
  systemNavigationBarIconBrightness: Brightness.dark,
);

ButtonStyle _stadium(Color fondo, Color letra, {double elev = 1}) => ButtonStyle(
      backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? linea : fondo),
      foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? gris : letra),
      overlayColor: WidgetStatePropertyAll(letra.withValues(alpha: 0.1)),
      elevation: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.disabled) ? 0 : (s.contains(WidgetState.pressed) ? elev + 2 : elev)),
      shadowColor: const WidgetStatePropertyAll(Colors.black54),
      minimumSize: const WidgetStatePropertyAll(Size(64, 56)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 22)),
      shape: const WidgetStatePropertyAll(StadiumBorder()),
      textStyle: WidgetStatePropertyAll(cond(20, weight: FontWeight.w700)),
      iconSize: const WidgetStatePropertyAll(24),
    );

/// Botón secundario tonal (fondo del color al 10 %, texto del color).
ButtonStyle tonal(Color c) => _stadium(c.withValues(alpha: 0.1), c, elev: 0);

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: azul,
      primary: azul,
      onPrimary: Colors.white,
      secondary: amarillo,
      onSecondary: tinta,
      error: rojo,
      surface: Colors.white,
      onSurface: tinta,
      surfaceTint: Colors.transparent,
    ),
    scaffoldBackgroundColor: panel,
  );
  final text = GoogleFonts.sairaTextTheme(base.textTheme).apply(bodyColor: tinta, displayColor: tinta);
  return base.copyWith(
    textTheme: text.copyWith(
      bodyMedium: text.bodyMedium?.copyWith(fontSize: 16),
      bodyLarge: text.bodyLarge?.copyWith(fontSize: 18),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: ZoomPageTransitionsBuilder(),
    }),
    appBarTheme: AppBarTheme(
      backgroundColor: azul,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 2,
      centerTitle: false,
      systemOverlayStyle: estiloBarras,
      titleTextStyle: cond(24, color: Colors.white),
      iconTheme: const IconThemeData(color: Colors.white, size: 26),
      actionsIconTheme: const IconThemeData(color: Colors.white, size: 26),
    ),
    // CTA: amarillo con texto navy (Terminar, Cerrar embarque, Guardar…)
    elevatedButtonTheme: ElevatedButtonThemeData(style: _stadium(amarillo, tinta)),
    // Primario: azul relleno.
    filledButtonTheme: FilledButtonThemeData(style: _stadium(azul, Colors.white)),
    // Secundario: tonal azul (reemplaza todos los botones con contorno).
    outlinedButtonTheme: OutlinedButtonThemeData(style: tonal(azul).copyWith(side: const WidgetStatePropertyAll(BorderSide.none))),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: azul,
        minimumSize: const Size(48, 48),
        shape: const StadiumBorder(),
        textStyle: cond(18, weight: FontWeight.w700),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(minimumSize: const Size(48, 48), shape: const CircleBorder()),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: tinta,
        selectedBackgroundColor: azul,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: linea),
        minimumSize: const Size(0, 48),
        textStyle: cond(18, weight: FontWeight.w700),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      elevation: 3,
      shadowColor: Colors.black26,
      height: 68,
      indicatorColor: azul,
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? Colors.white : gris, size: 26)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) =>
          cond(15, color: s.contains(WidgetState.selected) ? azul : gris, weight: s.contains(WidgetState.selected) ? FontWeight.w800 : FontWeight.w600)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      hintStyle: const TextStyle(color: gris),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: const BorderSide(color: azul, width: 2)),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 1,
      shadowColor: Colors.black26,
      margin: const EdgeInsets.symmetric(vertical: 6),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radioTarjeta)),
    ),
    listTileTheme: ListTileThemeData(
      minVerticalPadding: 12,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      iconColor: azul,
      titleTextStyle: GoogleFonts.saira(fontSize: 17, fontWeight: FontWeight.w600, color: tinta),
      subtitleTextStyle: GoogleFonts.saira(fontSize: 14, color: gris),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      showDragHandle: true,
      dragHandleColor: linea,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      contentTextStyle: GoogleFonts.saira(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: azul, linearTrackColor: linea),
    dividerTheme: const DividerThemeData(color: linea, thickness: 1, space: 1),
  );
}
