// Prueba con un teléfono conectado: flutter test test_real  (usa solo archivos propios)
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:hf_mirror/services/adb.dart';
import 'package:hf_mirror/services/contenido.dart';
import 'package:hf_mirror/services/transferencias.dart';

void main() {
  test('archivos', () async {
    Adb.otro = r'..\third_party\platform-tools\platform-tools\adb.exe';
    final serial = RegExp(r'^(\S+)\s+device\b', multiLine: true)
        .firstMatch((await Process.run(Adb.exe, ['devices'])).stdout as String)![1]!;
    final pc = await Directory.systemTemp.createTemp('hf_prueba');
    const tel = '/sdcard/Download/HF prueba ñ (1)';
    final t = Transferencias();
    Future<void> fin() async {
      while (t.hayActivas) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
    File crear(String n, int bytes) {
      final f = File('${pc.path}\\$n')..parent.createSync(recursive: true);
      final r = Random(1);
      final b = List.generate(1 << 20, (_) => r.nextInt(256));
      final s = f.openSync(mode: FileMode.write);
      for (var i = bytes; i > 0; i -= b.length) {
        s.writeFromSync(b, 0, min(i, b.length));
      }
      s.closeSync();
      return f;
    }
    try {
      final chico = crear("it's ñandú & 100% \$x.txt", 1234), vacio = crear('vacio.txt', 0), grande = crear('grande.bin', 150 << 20);
      crear('carpeta\\sub\\a.txt', 10);
      crear('carpeta\\b.txt', 20);
      final r = Stopwatch()..start();
      await t.enviar(serial, [chico.path, vacio.path, '${pc.path}\\carpeta', grande.path], carpeta: tel);
      await fin();
      print('enviar: ${t.lista.map((x) => '${x.nombre} ${x.estado.name} ${x.motivo}').join(' | ')}; ${(150 / r.elapsedMilliseconds * 1000).toStringAsFixed(1)} MB/s');
      expect(t.lista.every((x) => x.estado == EstadoT.listo), true);
      await t.enviar(serial, [chico.path], carpeta: tel);
      await fin();
      final l = (await listarTelefono(serial, tel))!;
      print(l.map((e) => '${e.nombre}${e.esCarpeta ? '/' : ' ${e.bytes}'}').join(' | '));
      expect(l.length, 5);
      expect(l.any((e) => e.nombre.endsWith(' (2).txt')), true);

      final vuelta = '${pc.path}\\vuelta';
      r.reset();
      t.traer(serial, [for (final e in l) if (!e.esCarpeta) (ruta: e.ruta, bytes: e.bytes)], vuelta);
      await fin();
      print('traer: ${(150 / r.elapsedMilliseconds * 1000).toStringAsFixed(1)} MB/s');
      await t.traerCarpeta(serial, '$tel/carpeta', vuelta);
      await fin();
      expect(File('$vuelta\\carpeta\\sub\\a.txt').lengthSync(), 10);
      final h = await Process.run('certutil', ['-hashfile', grande.path, 'SHA256']), h2 = await Process.run('certutil', ['-hashfile', '$vuelta\\grande.bin', 'SHA256']);
      expect((h.stdout as String).split('\n')[1], (h2.stdout as String).split('\n')[1]);
      expect(t.lista.every((x) => x.estado == EstadoT.listo), true);

      // Cancelar en ambos sentidos: no queda basura.
      for (final ida in [true, false]) {
        if (ida) {
          await t.enviar(serial, [grande.path], carpeta: '$tel/c');
        } else {
          t.traer(serial, [(ruta: '$tel/grande.bin', bytes: 150 << 20)], '${pc.path}\\c');
        }
        while (t.lista.first.hecho < 10 << 20) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        t.cancelar(t.lista.first);
        await Future<void>.delayed(const Duration(seconds: 3));
        expect(t.lista.first.estado, EstadoT.cancelado);
      }
      expect(await listarTelefono(serial, '$tel/c'), isEmpty);
      expect(Directory('${pc.path}\\c').listSync(), isEmpty);

      // Errores
      t.traer(serial, [(ruta: '$tel/no existe', bytes: 1)], vuelta);
      await t.enviar(serial, [chico.path], carpeta: '/system/hf');
      await t.enviar(serial, [(File('${pc.path}\\malo.apk')..writeAsStringSync('no es apk')).path]);
      await fin();
      print(t.lista.take(3).map((x) => '${x.nombre}: ${x.estado.name} ${x.motivo}').join(' | '));
      expect(t.lista.take(3).every((x) => x.estado == EstadoT.error), true);
      print('carpeta privada: ${(await listarTelefono(serial, '/data/data'))?.length}, no existe: ${await listarTelefono(serial, '$tel/zz')}, /sdcard: ${(await listarTelefono(serial, '/sdcard'))!.length}, PC sin permiso: ${await listarPc(r'C:\System Volume Information')}');
      print('espacio: ${await espacio(serial)}');

      // Galería: imagen propia
      final png = File('${pc.path}\\hf-prueba.png')..writeAsBytesSync(File('test/imagenes/inicio_960.png').readAsBytesSync());
      await t.enviar(serial, [png.path]);
      await fin();
      print('destino imagen: ${t.lista.first.destino}');
      r.reset();
      final m = (await listarMedios(serial))!;
      print('galería: ${m.length} en ${r.elapsedMilliseconds} ms');
      final mia = m.firstWhere((x) => x.ruta.endsWith('HF Mirror/hf-prueba.png'));
      final mini = Miniaturas(serial);
      r.reset();
      final d = await mini.pedir(mia);
      print('miniatura propia: ${d?.length} bytes en ${r.elapsedMilliseconds} ms');
      r.reset();
      final lote = await Future.wait(m.take(24).map(mini.pedir));
      print('24 recientes: ${lote.where((x) => x != null).length} en ${r.elapsedMilliseconds} ms');
      r.reset();
      final lote2 = await Future.wait(m.skip(m.length - 24).map(mini.pedir));
      print('24 antiguas: ${lote2.where((x) => x != null).length} en ${r.elapsedMilliseconds} ms');
      await Adb.shell(serial, "content delete --uri content://media/external/file --where '_id=${mia.id}'; rm -f ${Adb.q(t.lista.first.destino)}");
    } finally {
      await Adb.shell(serial, 'rm -rf ${Adb.q(tel)}; rmdir "/sdcard/Pictures/HF Mirror" 2>/dev/null');
      print('limpio: ${await Adb.shell(serial, 'ls -d ${Adb.q(tel)} "/sdcard/Pictures/HF Mirror" 2>&1')}');
      await pc.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}
