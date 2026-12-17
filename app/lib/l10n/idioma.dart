import 'dart:ui' show PlatformDispatcher;

import 'en.dart';

/// Idioma de la interfaz. El texto fuente está en español; [en] tiene la traducción al inglés.
enum Idioma { auto, es, en }

String _activo = 'es';

/// 'es' o 'en'.
String get idiomaActivo => _activo;
bool get enIngles => _activo == 'en';

/// Idioma de Windows: español si el preferido empieza por «es»; si no, inglés.
String idiomaDelSistema() {
  final p = PlatformDispatcher.instance;
  final c = p.locales.isNotEmpty ? p.locales.first.languageCode : p.locale.languageCode;
  return c.toLowerCase() == 'es' ? 'es' : 'en';
}

void ponerIdioma(Idioma i) => _activo = switch (i) {
  Idioma.es => 'es',
  Idioma.en => 'en',
  Idioma.auto => idiomaDelSistema(),
};

/// Texto en el idioma activo. [es] es la frase en español; cada `{clave}` se reemplaza con [v].
String tr(String es, [Map<String, Object?> v = const {}]) {
  var t = enIngles ? (en[es] ?? es) : es;
  v.forEach((k, x) => t = t.replaceAll('{$k}', '$x'));
  return t;
}

/// Número decimal con la coma o el punto que corresponde.
String decimal(double n, int cifras) {
  final s = n.toStringAsFixed(cifras);
  return enIngles ? s : s.replaceAll('.', ',');
}
