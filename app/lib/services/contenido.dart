import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'adb.dart';

class Entrada {
  Entrada(this.ruta, this.nombre, this.esCarpeta, this.bytes);
  final String ruta, nombre;
  final bool esCarpeta;
  final int bytes;
}

int _orden(Entrada a, Entrada b) =>
    a.esCarpeta != b.esCarpeta ? (a.esCarpeta ? -1 : 1) : a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase());

/// Null si la carpeta no se puede leer.
Future<List<Entrada>?> listarTelefono(String serial, String dir) async {
  final s = await Adb.shell(
    serial,
    'cd ${Adb.q(dir)} && find -L . -mindepth 1 -maxdepth 1 ! -name ".*" -exec stat -L -c "%F|%s|%n" {} + 2>/dev/null; echo "fin|\$?"',
  );
  if (!s.contains('fin|')) return null;
  if (s.trim() == 'fin|1' && (await Adb.shell(serial, '[ -r ${Adb.q(dir)} ] && echo si')).trim() != 'si') return null;
  final l = <Entrada>[];
  for (final x in const LineSplitter().convert(s)) {
    final p = x.split('|');
    if (p.length < 3) continue;
    final n = p.sublist(2).join('|').replaceFirst('./', '');
    l.add(Entrada('${dir == '/' ? '' : dir}/$n', n, p[0] == 'directory', int.tryParse(p[1]) ?? 0));
  }
  return l..sort(_orden);
}

Future<List<Entrada>?> listarPc(String dir) async {
  if (dir.isEmpty) {
    return [
      for (var c = 65; c < 91; c++)
        if (await Directory('${String.fromCharCode(c)}:\\').exists())
          Entrada('${String.fromCharCode(c)}:\\', '${String.fromCharCode(c)}:', true, 0),
    ];
  }
  try {
    final l = <Entrada>[];
    await for (final f in Directory(dir).list(followLinks: false)) {
      final n = f.path.split('\\').last;
      if (n.startsWith('.') || n.toLowerCase() == 'desktop.ini') continue;
      final carpeta = f is Directory || (f is Link && await FileSystemEntity.isDirectory(f.path));
      l.add(Entrada(f.path, n, carpeta, f is File ? await f.length() : 0));
    }
    return l..sort(_orden);
  } on FileSystemException {
    return null;
  }
}

/// (libres, total) en bytes.
Future<(int, int)?> espacio(String serial) async {
  final l = (await Adb.shell(serial, 'df -k /sdcard')).trim().split('\n').last.split(RegExp(r'\s+'));
  if (l.length < 4) return null;
  final t = int.tryParse(l[1]), d = int.tryParse(l[3]);
  return t == null || d == null ? null : (d * 1024, t * 1024);
}

class Medio {
  Medio(this.id, this.video, this.bytes, this.fecha, this.ms, this.ruta);
  final int id, bytes, ms;
  final bool video;
  final DateTime fecha;
  final String ruta;
  bool get captura => ruta.toLowerCase().contains('screenshot');
  String get duracion {
    final s = (ms / 1000).round();
    return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
  }
}

List<Medio> leerMedios(String s) {
  final r = RegExp(
    r'^Row: \d+ _id=(\d+), media_type=(\d), _size=(\w+), datetaken=(\w+), date_added=(\w+), duration=(\w+), _data=(.+)$',
  );
  final l = <Medio>[];
  for (final x in const LineSplitter().convert(s)) {
    final m = r.firstMatch(x);
    if (m == null) continue;
    var f = int.tryParse(m[4]!) ?? 0;
    if (f <= 0) f = (int.tryParse(m[5]!) ?? 0) * 1000;
    l.add(
      Medio(
        int.parse(m[1]!),
        m[2] == '3',
        int.tryParse(m[3]!) ?? 0,
        DateTime.fromMillisecondsSinceEpoch(f),
        int.tryParse(m[6]!) ?? 0,
        m[7]!,
      ),
    );
  }
  return l..sort((a, b) => b.fecha.compareTo(a.fecha));
}

/// Galería del teléfono, de lo más nuevo a lo más viejo. Null si el teléfono no respondió.
Future<List<Medio>?> listarMedios(String serial) async {
  final s = await Adb.shell(
    serial,
    'content query --uri content://media/external/file '
    '--projection _id:media_type:_size:datetaken:date_added:duration:_data '
    '--where "media_type=1 OR media_type=3"',
    segundos: 60,
  );
  return s.contains('Row:') || s.contains('No result') ? leerMedios(s) : null;
}

/// Miniaturas del teléfono, por lotes. Primero las que Android ya tiene hechas.
class Miniaturas {
  Miniaturas(this.serial);
  final String serial;
  final _listas = <int, Uint8List?>{}; // en orden de uso
  final _pedidas = <int, (Medio, Completer<Uint8List?>)>{};
  bool _ocupado = false;
  static const _max = 1500;

  Uint8List? lista(int id) => _listas[id];
  bool tiene(int id) => _listas.containsKey(id);

  Future<Uint8List?> pedir(Medio m) {
    if (_listas.containsKey(m.id)) return Future.value(_listas[m.id]);
    final c = _pedidas.putIfAbsent(m.id, () => (m, Completer<Uint8List?>())).$2;
    scheduleMicrotask(_trabajar);
    return c.future;
  }

  void olvidar(int id) => _pedidas.remove(id); // ya no se ve en pantalla

  Future<void> _trabajar() async {
    if (_ocupado) return;
    _ocupado = true;
    while (_pedidas.isNotEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 40)); // junta lo que se pide a la vez
      if (_pedidas.isEmpty) break;
      final todas = _pedidas.values.toList();
      final lote = todas.sublist(todas.length > 24 ? todas.length - 24 : 0); // lo último que se ve
      for (final (m, _) in lote) {
        _pedidas.remove(m.id);
      }
      final hechas = await _rapidas(lote);
      final faltan = [
        for (final x in lote)
          if (!hechas.contains(x.$1.id)) x,
      ];
      for (var i = 0; i < faltan.length; i += 6) {
        final parte = faltan.sublist(i, i + 6 > faltan.length ? faltan.length : i + 6);
        final d = await Future.wait([
          for (final (m, _) in parte)
            Adb.bytes(
              serial,
              'content read --uri content://media/external/${m.video ? 'video' : 'images'}/media/${m.id}/thumbnail 2>/dev/null',
            ),
        ]);
        for (var k = 0; k < parte.length; k++) {
          _guardar(parte[k], d[k].length > 100 && _esImagen(d[k]) ? d[k] : null);
        }
      }
    }
    _ocupado = false;
  }

  static bool _esImagen(Uint8List b) =>
      (b[0] == 0xFF && b[1] == 0xD8) || (b[0] == 0x89 && b[1] == 0x50) || (b[0] == 0x52 && b[1] == 0x49);

  Future<Set<int>> _rapidas(List<(Medio, Completer<Uint8List?>)> lote) async {
    final orden = StringBuffer('f(){ if [ -s "\$2" ]; then echo "\$1 \$(stat -c %s "\$2")"; cat "\$2"; fi; }; ');
    for (final (m, _) in lote) {
      orden.write('f ${m.id} /sdcard/${m.video ? 'Movies' : 'Pictures'}/.thumbnails/${m.id}.jpg; ');
    }
    final b = await Adb.bytes(serial, orden.toString());
    final hechas = <int>{};
    var p = 0;
    while (p < b.length) {
      final n = b.indexOf(10, p);
      if (n < 0) break;
      final c = ascii.decode(b.sublist(p, n), allowInvalid: true).trim().split(' ');
      final id = int.tryParse(c.first), tam = c.length == 2 ? int.tryParse(c[1]) : null;
      if (id == null || tam == null || n + 1 + tam > b.length) break;
      final x = lote.where((x) => x.$1.id == id).firstOrNull;
      final d = Uint8List.fromList(b.sublist(n + 1, n + 1 + tam));
      if (x != null && d.length > 100 && _esImagen(d)) {
        _guardar(x, d);
        hechas.add(id);
      }
      p = n + 1 + tam;
    }
    return hechas;
  }

  void _guardar((Medio, Completer<Uint8List?>) x, Uint8List? d) {
    if (_listas.length >= _max) _listas.remove(_listas.keys.first);
    _listas[x.$1.id] = d;
    x.$2.complete(d);
  }
}
