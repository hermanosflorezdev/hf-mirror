import 'package:material_ui/material_ui.dart';

abstract final class C {
  static const menta = Color(0xFF4ADE9F), noche = Color(0xFF0E1014), barra = Color(0xFF0A0C10);
  static const panel = Color(0xFF14171D), grafito = Color(0xFF1A1E26), borde = Color(0xFF262B35);
  static const linea = Color(0xFF1F242D), nube = Color(0xFFE8EAED), texto2 = Color(0xFF9AA3B2);
  static const grabar = Color(0xFFFF5A5F), aviso = Color(0xFFF5B44A);
  static const mentaFondo = Color(0xFF13261E), avisoFondo = Color(0xFF2A2213), activo = Color(0xFF1F2530);
}

final tema = ThemeData(
  brightness: Brightness.dark,
  fontFamily: 'Inter',
  scaffoldBackgroundColor: C.noche,
  colorScheme: const ColorScheme.dark(
    primary: C.menta,
    onPrimary: C.noche,
    surface: C.grafito,
    onSurface: C.nube,
    error: C.grabar,
  ),
);
