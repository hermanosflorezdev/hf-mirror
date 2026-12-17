import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../l10n/idioma.dart';

/// Acceso a adb, siempre local.
abstract final class Adb {
  static String? otro; // solo para pruebas
  static String get exe => otro ?? '${File(Platform.resolvedExecutable).parent.path}\\adb.exe';
  static const _texto = Utf8Codec(allowMalformed: true);

  /// Comillas para la consola del teléfono.
  static String q(String s) => "'${s.replaceAll("'", r"'\''")}'";

  static Future<String> shell(String serial, String orden, {int segundos = 30}) async {
    try {
      final r = await Process.run(
        exe,
        ['-s', serial, 'shell', orden],
        stdoutEncoding: _texto,
        stderrEncoding: _texto,
      ).timeout(Duration(seconds: segundos));
      return r.stdout as String;
    } catch (_) {
      return '';
    }
  }

  /// Salida sin traducir (imágenes).
  static Future<Uint8List> bytes(String serial, String orden) async {
    try {
      final p = await Process.start(exe, ['-s', serial, 'exec-out', orden]);
      unawaited(p.stderr.drain<void>());
      final b = BytesBuilder(copy: false);
      await p.stdout
          .forEach(b.add)
          .timeout(
            const Duration(seconds: 40),
            onTimeout: () {
              p.kill();
            },
          );
      return b.takeBytes();
    } catch (_) {
      return Uint8List(0);
    }
  }

  /// Devuelve null si se instaló, o el motivo en español.
  static Future<String?> instalar(String serial, String apk, void Function(Process) alEmpezar) async {
    final p = await Process.start(exe, ['-s', serial, 'install', '-r', apk]);
    alEmpezar(p);
    final salidas = await Future.wait([
      p.stdout.transform(_texto.decoder).join(),
      p.stderr.transform(_texto.decoder).join(),
    ]);
    if (await p.exitCode == 0 && salidas[0].contains('Success')) return null;
    final s = salidas.join(' ');
    return switch (s) {
      _ when s.contains('USER_RESTRICTED') => tr(
        'El teléfono no lo permitió. Acepta el aviso que sale en su pantalla o activa «Instalar vía USB» en Opciones de desarrollador.',
      ),
      _ when s.contains('UPDATE_INCOMPATIBLE') => tr('Ya hay una versión con otra firma. Desinstálala primero.'),
      _ when s.contains('VERSION_DOWNGRADE') => tr('El teléfono tiene una versión más nueva.'),
      _ when s.contains('INSUFFICIENT_STORAGE') => tr('No hay espacio en el teléfono.'),
      _ when s.contains('OLDER_SDK') => tr('La app necesita un Android más nuevo.'),
      _ when s.contains('NO_MATCHING_ABIS') => tr('La app no es compatible con este teléfono.'),
      _ when s.contains('INVALID_APK') || s.contains('PARSE_FAILED') || s.contains('Failed to parse') => tr(
        'El archivo APK está dañado o no es válido.',
      ),
      _ => tr('No se pudo instalar.'),
    };
  }
}

class ErrorSync implements Exception {
  ErrorSync(this.texto);
  final String texto;
  @override
  String toString() => texto;
}

/// Copia de archivos con el protocolo «sync» del servidor adb local (puerto 5037).
/// Se usa en vez de `adb push/pull` para conocer el avance y poder cancelar.
class Sync {
  Sync._(this._s) : _it = StreamIterator(_s);
  final Socket _s;
  final StreamIterator<Uint8List> _it;
  Uint8List _resto = Uint8List(0);
  bool _cerrado = false;

  static Future<Sync> abrir(String serial) async {
    final s = await Socket.connect('127.0.0.1', 5037, timeout: const Duration(seconds: 5));
    s.setOption(SocketOption.tcpNoDelay, true);
    unawaited(s.done.then((_) {}, onError: (_) {}));
    final y = Sync._(s);
    try {
      await y._servicio('host:transport:$serial');
      await y._servicio('sync:');
    } catch (_) {
      y.cerrar();
      rethrow;
    }
    return y;
  }

  void cerrar() {
    if (_cerrado) return;
    _cerrado = true;
    _s.destroy();
  }

  Future<Uint8List> _leer(int n) async {
    final b = BytesBuilder(copy: false);
    while (b.length < n) {
      if (_resto.isEmpty) {
        if (!await _it.moveNext()) throw ErrorSync(tr('Se perdió la conexión con el teléfono'));
        _resto = _it.current;
      }
      final falta = n - b.length;
      if (_resto.length <= falta) {
        b.add(_resto);
        _resto = Uint8List(0);
      } else {
        b.add(Uint8List.sublistView(_resto, 0, falta));
        _resto = Uint8List.sublistView(_resto, falta);
      }
    }
    return b.takeBytes();
  }

  Future<void> _servicio(String n) async {
    final d = utf8.encode(n);
    _s.add(ascii.encode(d.length.toRadixString(16).padLeft(4, '0')));
    _s.add(d);
    if (ascii.decode(await _leer(4)) != 'OKAY') throw ErrorSync(tr('El teléfono no está conectado'));
  }

  void _pedir(String id, int n, [List<int>? datos]) {
    final h = ByteData(8);
    for (var i = 0; i < 4; i++) {
      h.setUint8(i, id.codeUnitAt(i));
    }
    h.setUint32(4, n, Endian.little);
    _s.add(h.buffer.asUint8List());
    if (datos != null) _s.add(datos);
  }

  Future<(String, int)> _respuesta() async {
    final r = await _leer(8);
    return (ascii.decode(r.sublist(0, 4)), ByteData.sublistView(r).getUint32(4, Endian.little));
  }

  Future<Never> _fallo(int n) async {
    final m = utf8.decode(await _leer(n.clamp(0, 4096)), allowMalformed: true);
    throw ErrorSync(
      m.contains('No space')
          ? tr('No hay espacio en el teléfono')
          : m.contains('ermission') || m.contains('Read-only')
          ? tr('El teléfono no permite usar esa carpeta')
          : m.contains('No such file')
          ? tr('El archivo ya no está en el teléfono')
          : tr('El teléfono rechazó la copia'),
    );
  }

  Future<void> enviar(File origen, String destino, void Function(int) avance) async {
    final ruta = utf8.encode('$destino,33188');
    if (ruta.length > 1024) throw ErrorSync(tr('El nombre del archivo es demasiado largo'));
    // Fecha de hoy: con la original, el archivo queda perdido entre los viejos del teléfono.
    final fecha = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final f = await origen.open();
    try {
      _pedir('SEND', ruta.length, ruta);
      var hecho = 0;
      while (true) {
        final b = await f.read(65536);
        if (b.isEmpty) break;
        if (_cerrado) throw ErrorSync(tr('Cancelado'));
        _pedir('DATA', b.length, b);
        hecho += b.length;
        if (hecho % (4 * 65536) == 0) await _s.flush();
        avance(hecho);
      }
      _pedir('DONE', fecha);
      await _s.flush();
    } on SocketException {
      throw ErrorSync(tr('Se perdió la conexión con el teléfono'));
    } finally {
      await f.close();
    }
    final (id, n) = await _respuesta();
    if (id != 'OKAY') await _fallo(n);
  }

  Future<void> traer(String origen, File destino, void Function(int) avance) async {
    final ruta = utf8.encode(origen);
    _pedir('RECV', ruta.length, ruta);
    final f = await destino.open(mode: FileMode.write);
    try {
      var hecho = 0;
      while (true) {
        final (id, n) = await _respuesta();
        if (id == 'DONE') break;
        if (id != 'DATA') await _fallo(n);
        if (n > 1 << 20) throw ErrorSync(tr('Respuesta inesperada del teléfono'));
        await f.writeFrom(await _leer(n));
        avance(hecho += n);
      }
    } finally {
      await f.close();
    }
  }
}
