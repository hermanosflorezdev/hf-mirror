import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hf_mirror/services/actualizaciones.dart';

void main() {
  String json(String v, String url, String h, {bool ob = false}) =>
      jsonEncode({'version': v, 'url': url, 'sha256': h, 'obligatoria': ob, 'notas': '- Uno'});
  final h = 'a' * 64;
  const bien = 'https://hermanosflorez.com/hfmirror/x.exe';

  test('la versión es la de pubspec', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $versionApp+'));
  });

  test('qué se acepta', () {
    expect(NuevaVersion.leer(json('1.10.0', bien, h), actual: '1.9.0'), isNotNull);
    for (final (n, j) in [
      ('igual', json('1.9.0', bien, h)),
      ('vieja', json('1.2.0', bien, h)),
      ('sin cifrar', json('2.0.0', 'http://hermanosflorez.com/x.exe', h)),
      ('otro sitio', json('2.0.0', 'https://hermanosflorez.com.malo.net/x.exe', h)),
      ('otro sitio 2', json('2.0.0', 'https://nohermanosflorez.com/x.exe', h)),
      ('sin hash', json('2.0.0', bien, '')),
      ('roto', '{'),
      ('html', '<html>'),
    ]) {
      expect(NuevaVersion.leer(j, actual: '1.9.0'), isNull, reason: n);
    }
  });

  group('descarga', () {
    late HttpServer s;
    final exe = List.generate(300000, (i) => i % 251);
    var hash = '', otroSitio = false;
    setUp(() async {
      hash = '${sha256.convert(exe)}';
      otroSitio = false;
      s = await HttpServer.bind('127.0.0.1', 0);
      s.listen((r) {
        if (r.uri.path == '/version.json') {
          r.response.write(json('9.0.0', 'http://127.0.0.1:${s.port}/a.exe', hash));
        } else if (otroSitio) {
          r.response.redirect(Uri.parse('http://localhost:${s.port}/b.exe'));
          return;
        } else {
          r.response.add(exe);
        }
        r.response.close();
      });
    });
    tearDown(() => s.close(force: true));
    Actualizaciones nuevo() => Actualizaciones(
      origen: Uri.parse('http://127.0.0.1:${s.port}/version.json'),
      permitida: (u) => u.host == '127.0.0.1',
    );

    test('correcta', () async {
      final a = nuevo();
      expect(await a.buscar(), isTrue);
      expect(a.estado, EstadoAct.hay);
      expect(await a.descargar(), isTrue);
      expect(await a.instalador!.length(), exe.length);
      a.instalador!.parent.deleteSync(recursive: true);
    });
    test('dañada: no se ejecuta', () async {
      hash = 'b' * 64;
      final a = nuevo();
      await a.buscar();
      expect(await a.descargar(), isFalse);
      expect([a.estado, a.instalador], [EstadoAct.error, null]);
    });
    test('redirigida a otro sitio: se rechaza', () async {
      otroSitio = true;
      final a = nuevo();
      await a.buscar();
      expect(await a.descargar(), isFalse);
      expect(a.instalador, isNull);
    });
    test('sin internet: silencio', () async {
      final a = nuevo();
      await s.close(force: true);
      expect(await a.buscar(), isFalse);
      expect([a.estado, a.nueva], [EstadoAct.nada, null]);
    });
  });
}
