import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hf_core/hf_core.dart';

import '../l10n/idioma.dart';
import 'adb.dart';

enum EstadoT { espera, copiando, instalando, listo, error, cancelado }

class Transferencia {
  Transferencia(this.serial, this.origen, this.destino, this.total, {required this.alTelefono, this.apk = false});
  final String serial, origen;
  String destino;
  final int total;
  final bool alTelefono, apk;
  int hecho = 0;
  double velocidad = 0; // bytes por segundo
  EstadoT estado = EstadoT.espera;
  String motivo = '';
  void Function()? _cortar;

  String get nombre => origen.split(RegExp(r'[\\/]')).last;
  bool get activa => estado == EstadoT.espera || estado == EstadoT.copiando || estado == EstadoT.instalando;
  double get fraccion => total == 0 ? (estado == EstadoT.listo ? 1 : 0) : (hecho / total).clamp(0, 1);
}

String tamano(int b) {
  if (b < 1024) return '$b B';
  final (n, u) = b < 1048576
      ? (b / 1024, 'KB')
      : b < 1073741824
      ? (b / 1048576, 'MB')
      : (b / 1073741824, 'GB');
  return '${n >= 10 || u == 'KB' ? n.round() : decimal(n, 1)} $u';
}

const _imagenes = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'heif', 'bmp', 'dng', 'avif'};
const _videos = {'mp4', 'mov', 'mkv', 'webm', '3gp', 'avi', 'm4v'};
String extension(String n) => n.contains('.') ? n.split('.').last.toLowerCase() : '';

/// Nombre válido en Windows a partir de uno del teléfono.
String nombreWindows(String n) {
  var s = n.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_').replaceAll(RegExp(r'[. ]+$'), '');
  if (RegExp(r'^(con|prn|aux|nul|com\d|lpt\d)(\.|$)', caseSensitive: false).hasMatch(s)) s = '_$s';
  return s.isEmpty ? 'archivo' : s;
}

String _conNumero(String nombre, int i) {
  if (i == 1) return nombre;
  final p = nombre.lastIndexOf('.');
  return p > 0 ? '${nombre.substring(0, p)} ($i)${nombre.substring(p)}' : '$nombre ($i)';
}

/// Cola de copias: una a la vez por teléfono.
class Transferencias extends ChangeNotifier {
  final lista = <Transferencia>[]; // la más nueva primero
  final _ocupados = <String>{};
  final alTerminar = StreamController<Transferencia>.broadcast();
  DateTime _ultimo = DateTime(0);

  bool get hayActivas => lista.any((t) => t.activa);

  void _avisar({bool ya = false}) {
    final n = DateTime.now();
    if (!ya && n.difference(_ultimo).inMilliseconds < 120) return;
    _ultimo = n;
    notifyListeners();
  }

  void limpiar() {
    lista.removeWhere((t) => !t.activa);
    _avisar(ya: true);
  }

  void cancelar(Transferencia t) {
    if (!t.activa) return;
    t.estado = EstadoT.cancelado;
    t._cortar?.call();
    _avisar(ya: true);
  }

  void _encolar(Iterable<Transferencia> nuevas) {
    for (final t in nuevas) {
      lista.insert(0, t);
      unawaited(_trabajar(t.serial));
    }
    if (lista.length > 500) lista.removeWhere((t) => !t.activa);
    _avisar(ya: true);
  }

  /// Archivos y carpetas del PC. Sin [carpeta], cada tipo va a su sitio y los APK se instalan.
  Future<void> enviar(String serial, List<String> rutas, {String? carpeta}) async {
    final nuevas = <Transferencia>[];
    for (final r in rutas) {
      final nombre = r.split('\\').last;
      if (await FileSystemEntity.isDirectory(r)) {
        final base = '${carpeta ?? '/sdcard/Download'}/$nombre';
        try {
          await for (final f in Directory(r).list(recursive: true, followLinks: false)) {
            if (f is! File) continue;
            final rel = f.path.substring(r.length).replaceAll('\\', '/');
            nuevas.add(Transferencia(serial, f.path, '$base$rel', await f.length(), alTelefono: true));
          }
        } on FileSystemException {
          continue; // carpeta sin permiso de lectura
        }
        continue;
      }
      final f = File(r);
      if (!await f.exists()) continue;
      final ext = extension(nombre);
      final instala = carpeta == null && ext == 'apk';
      final dir =
          carpeta ??
          (_imagenes.contains(ext) || _videos.contains(ext) ? '/sdcard/Pictures/HF Mirror' : '/sdcard/Download');
      nuevas.add(
        Transferencia(serial, r, instala ? '' : '$dir/$nombre', await f.length(), alTelefono: true, apk: instala),
      );
    }
    _encolar(nuevas);
  }

  void traer(String serial, Iterable<({String ruta, int bytes})> archivos, String carpeta) => _encolar([
    for (final a in archivos)
      Transferencia(serial, a.ruta, '$carpeta\\${nombreWindows(a.ruta.split('/').last)}', a.bytes, alTelefono: false),
  ]);

  /// Carpeta completa del teléfono.
  Future<void> traerCarpeta(String serial, String ruta, String carpeta) async {
    final s = await Adb.shell(serial, 'find ${Adb.q(ruta)} -type f -exec stat -c "%s|%n" {} +', segundos: 60);
    final base = '$carpeta\\${nombreWindows(ruta.split('/').last)}';
    _encolar([
      for (final l in s.split('\n').map((l) => l.trimRight()).where((l) => l.contains('|')))
        Transferencia(
          serial,
          l.substring(l.indexOf('|') + 1),
          [
            base,
            ...l.substring(l.indexOf('|') + 1 + ruta.length).split('/').where((p) => p.isNotEmpty).map(nombreWindows),
          ].join('\\'),
          int.tryParse(l.substring(0, l.indexOf('|'))) ?? 0,
          alTelefono: false,
        ),
    ]);
  }

  Future<void> _trabajar(String serial) async {
    if (!_ocupados.add(serial)) return;
    try {
      while (true) {
        final t = lista.where((t) => t.serial == serial && t.estado == EstadoT.espera).lastOrNull;
        if (t == null) break;
        t.estado = t.apk ? EstadoT.instalando : EstadoT.copiando;
        _avisar(ya: true);
        try {
          await (t.apk
              ? _instalar(t)
              : t.alTelefono
              ? _enviar(t)
              : _traer(t));
          if (t.estado != EstadoT.cancelado) {
            t.estado = EstadoT.listo;
            t.hecho = t.total;
          }
        } catch (e) {
          if (t.estado != EstadoT.cancelado) {
            t.estado = EstadoT.error;
            t.motivo = e is ErrorSync
                ? e.texto
                : e is FileSystemException && e.osError?.errorCode == 112
                ? tr('No hay espacio en el PC')
                : e is FileSystemException
                ? tr('No se pudo leer o guardar el archivo en el PC')
                : tr('No se pudo copiar');
          }
        }
        t._cortar = null;
        alTerminar.add(t);
        _avisar(ya: true);
      }
    } finally {
      _ocupados.remove(serial);
    }
  }

  void Function(int) _medidor(Transferencia t) {
    final reloj = Stopwatch()..start();
    var antes = 0;
    return (n) {
      t.hecho = n;
      if (reloj.elapsedMilliseconds >= 500) {
        final v = (n - antes) * 1000 / reloj.elapsedMilliseconds;
        t.velocidad = t.velocidad == 0 ? v : t.velocidad * 0.5 + v * 0.5;
        antes = n;
        reloj.reset();
      }
      _avisar();
    };
  }

  Future<void> _enviar(Transferencia t) async {
    final p = t.destino.lastIndexOf('/');
    final dir = t.destino.substring(0, p), nombre = t.destino.substring(p + 1);
    for (var i = 1; ; i++) {
      t.destino = '$dir/${_conNumero(nombre, i)}';
      final r = await Adb.shell(t.serial, '[ -e ${Adb.q(t.destino)} ] && echo si || echo no');
      if (r.trim() == 'no') break;
      if (r.trim() != 'si') throw ErrorSync(tr('El teléfono no está conectado'));
    }
    final s = await Sync.abrir(t.serial);
    t._cortar = s.cerrar;
    var bien = false;
    try {
      if (t.estado == EstadoT.cancelado) return;
      await s.enviar(File(t.origen), t.destino, _medidor(t));
      bien = true;
    } finally {
      s.cerrar();
      if (!bien) await Adb.shell(t.serial, 'rm -f ${Adb.q(t.destino)}');
    }
    // Aparece en la galería del teléfono sin reiniciar.
    await Adb.shell(
      t.serial,
      'content call --uri content://media --method scan_file --arg ${Adb.q(t.destino)} >/dev/null 2>&1',
    );
  }

  Future<void> _traer(Transferencia t) async {
    final p = t.destino.lastIndexOf('\\');
    final dir = t.destino.substring(0, p), nombre = t.destino.substring(p + 1);
    await Directory(dir).create(recursive: true);
    for (var i = 1; ; i++) {
      t.destino = '$dir\\${_conNumero(nombre, i)}';
      if (await FileSystemEntity.type(t.destino) == FileSystemEntityType.notFound) break;
    }
    final parcial = File('${t.destino}.hfparcial');
    final s = await Sync.abrir(t.serial);
    t._cortar = s.cerrar;
    try {
      if (t.estado == EstadoT.cancelado) return;
      await s.traer(t.origen, parcial, _medidor(t));
      await parcial.rename(t.destino);
    } finally {
      s.cerrar();
      if (await parcial.exists()) await parcial.delete();
    }
  }

  Future<void> _instalar(Transferencia t) async {
    final e = await Adb.instalar(t.serial, t.origen, (p) => t._cortar = p.kill);
    if (e != null) throw ErrorSync(e);
  }
}

/// Muestra el avance de lo que se soltó en la ventana del teléfono.
class AvisosVentana {
  AvisosVentana(this.t) {
    t.addListener(_avance);
    t.alTerminar.stream.listen(_fin);
  }
  final Transferencias t;
  final _listos = <String, int>{};
  final _fallos = <String, String>{};
  DateTime _ultimo = DateTime(0);

  void _avance() {
    final n = DateTime.now();
    if (n.difference(_ultimo).inMilliseconds < 500) return;
    _ultimo = n;
    for (final x in t.lista.where((x) => x.estado == EstadoT.copiando || x.estado == EstadoT.instalando)) {
      final faltan = t.lista.where((y) => y.serial == x.serial && y.activa).length;
      HfCore.aviso(
        x.serial,
        x.estado == EstadoT.instalando
            ? tr('Instalando {nombre}… Si el teléfono pregunta, acepta.', {'nombre': x.nombre})
            : '${x.alTelefono ? tr('Enviando') : tr('Copiando')} ${(x.fraccion * 100).round()} %'
                  '${faltan > 1 ? tr(' · faltan {n}', {'n': faltan}) : ''}',
      );
    }
  }

  void _fin(Transferencia x) {
    if (x.estado == EstadoT.listo) _listos.update(x.serial, (n) => n + 1, ifAbsent: () => 1);
    if (x.estado == EstadoT.error) _fallos[x.serial] = x.motivo;
    if (t.lista.any((y) => y.serial == x.serial && y.activa)) return;
    final n = _listos.remove(x.serial) ?? 0, f = _fallos.remove(x.serial);
    final dir = x.destino.contains('/') ? x.destino.substring(0, x.destino.lastIndexOf('/')) : '';
    final donde = !x.alTelefono
        ? tr(' en el PC')
        : switch (dir) {
            '/sdcard/Download' => tr(' en Descargas del teléfono'),
            '/sdcard/Pictures/HF Mirror' => tr(' en la Galería, álbum HF Mirror'),
            _ => tr(' en el teléfono'),
          };
    final texto = f != null
        ? tr('Error: {motivo}', {'motivo': f})
        : n == 0
        ? tr('Cancelado')
        : x.apk && n == 1
        ? tr('App instalada: {nombre}', {'nombre': x.nombre})
        : '${n == 1 ? tr('1 archivo') : tr('{n} archivos', {'n': n})}$donde';
    HfCore.aviso(x.serial, texto);
  }
}
