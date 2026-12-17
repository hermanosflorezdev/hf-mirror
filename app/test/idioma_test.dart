import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hf_mirror/l10n/en.dart';
import 'package:hf_mirror/l10n/idioma.dart';
import 'package:hf_mirror/services/ajustes.dart';

/// Lee los textos de cada tr('…') del código, también los partidos en varias líneas.
List<String> clavesDelCodigo() {
  final lit = RegExp(r"""\s*'((?:[^'\\\n]|\\.)*)'""");
  final claves = <String>[];
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
    if (!f.path.endsWith('.dart') || f.path.contains('l10n')) continue;
    final s = f.readAsStringSync();
    for (final m in RegExp(r'\btr\(').allMatches(s)) {
      var i = m.end;
      final partes = <String>[];
      for (var x = lit.matchAsPrefix(s, i); x != null; x = lit.matchAsPrefix(s, i)) {
        partes.add(x[1]!.replaceAll(r'\n', '\n').replaceAll(r"\'", "'"));
        i = x.end;
      }
      if (partes.isNotEmpty) claves.add(partes.join());
    }
  }
  return claves;
}

Set<String> datos(String s) => {for (final m in RegExp(r'\{(\w+)\}').allMatches(s)) m[1]!};

void main() {
  tearDown(() => ponerIdioma(Idioma.es));

  test('cada texto tiene su traducción al inglés', () {
    final claves = clavesDelCodigo();
    expect(claves.length, greaterThan(250));
    final faltan = [
      for (final k in claves)
        if (!en.containsKey(k) && !RegExp(r'^[\d\s.,·×%A-Z]*$').hasMatch(k)) k,
    ];
    expect(faltan, isEmpty);
  });

  test('las traducciones tienen los mismos {datos}', () {
    for (final e in en.entries) {
      expect(datos(e.value), datos(e.key), reason: e.key);
    }
  });

  test('textos de las listas: calidades, atajos', () {
    for (final c in Calidad.values) {
      expect(en.containsKey(c.nombre), isTrue, reason: c.nombre);
    }
    for (final a in Accion.values) {
      expect(en.containsKey(a.nombre), isTrue, reason: a.nombre);
    }
  });

  test('tr cambia con el idioma y reemplaza los datos', () {
    expect(tr('Hace {n} min', {'n': 5}), 'Hace 5 min');
    ponerIdioma(Idioma.en);
    expect(tr('Hace {n} min', {'n': 5}), '5 min ago');
    expect(Calidad.equilibrado.nombre, 'Balanced');
    expect(decimal(2.45, 1), anyOf('2.5', '2.4'));
    ponerIdioma(Idioma.es);
    expect(decimal(2.25, 1), contains(','));
  });

  test('el idioma se guarda en los ajustes', () {
    final dir = Directory.systemTemp.createTempSync('hfm');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}\\ajustes.json');
    Ajustes()
      ..archivo = f
      ..idioma = Idioma.en
      ..guardar();
    expect((Ajustes()..cargar(f)).idioma, Idioma.en);
    f.writeAsStringSync('{"idioma": "fr"}');
    expect((Ajustes()..cargar(f)).idioma, Idioma.auto);
  });
}
