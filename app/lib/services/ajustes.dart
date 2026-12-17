import 'dart:convert';
import 'dart:io';

import '../l10n/idioma.dart';

enum Calidad {
  fluido('Fluido', '60 fps · 720p', 720, 60, 5000000),
  equilibrado('Equilibrado', '60 fps · 1080p', 1080, 60, 8000000),
  maxima('Máxima', '120 fps · nativa', 0, 120, 16000000);

  const Calidad(this._nombre, this._detalle, this.ladoCorto, this.fps, this.bitrate);
  final String _nombre, _detalle;
  String get nombre => tr(_nombre);
  String get detalle => tr(_detalle);
  final int ladoCorto, fps, bitrate;
}

/// Atajos de la ventana del teléfono, en el orden del núcleo C++.
enum Accion {
  grabar('Grabar o detener', 0x100 | 0x52),
  captura('Captura de pantalla', 0x100 | 0x53),
  inicio('Inicio', 0x100 | 0x48),
  atras('Atrás', 0x100 | 0x42),
  completa('Pantalla completa', 0x7A);

  const Accion(this._nombre, this.normal);
  final String _nombre;
  String get nombre => tr(_nombre);
  final int normal;
}

/// Combinación: tecla virtual de Windows + 0x100 (Ctrl) + 0x200 (Shift).
String textoAtajo(int c) {
  final vk = c & 0xFF;
  return [
    if (c & 0x100 != 0) 'Ctrl',
    if (c & 0x200 != 0) 'Shift',
    if (vk >= 0x70 && vk <= 0x7B) 'F${vk - 0x6F}' else String.fromCharCode(vk),
  ].join(' + ');
}

/// Motivo por el que no se puede usar, o null.
String? errorAtajo(int c, Accion para, List<int> actuales) {
  final vk = c & 0xFF, ctrl = c & 0x100 != 0;
  final funcion = vk >= 0x70 && vk <= 0x7B, letra = vk >= 0x41 && vk <= 0x5A, numero = vk >= 0x30 && vk <= 0x39;
  if (!funcion && !letra && !numero) return tr('Usa una letra, un número o F1 a F12.');
  if (vk == 0x79) return tr('F10 la usa Windows.');
  if (!funcion && !ctrl) return tr('Las letras y números necesitan Ctrl.');
  if (ctrl && const [0x41, 0x43, 0x56, 0x58, 0x5A].contains(vk)) {
    return tr('{atajo} se usa para copiar, pegar o deshacer.', {'atajo': textoAtajo(c)});
  }
  for (final a in Accion.values) {
    if (a != para && actuales[a.index] == c) return tr('Ya se usa para «{accion}».', {'accion': a.nombre});
  }
  return null;
}

/// Ajustes en `%APPDATA%\HF Mirror\ajustes.json`.
class Ajustes {
  int ladoCorto = 1080, fps = 60, bitrate = 8000000;
  bool h265 = false, mkv = false;
  String carpeta = '';
  bool toques = true, audio = true;
  bool controlar = true, portapapeles = true, apagar = false, despierto = true, historial = true;
  bool abrirAlConectar = true, encima = true, conWindows = false, buscarVersion = true;
  Idioma idioma = Idioma.auto;
  List<int> atajos = [for (final a in Accion.values) a.normal];

  /// Teléfonos con Wi-Fi activado: serial de fábrica → (ip, nombre).
  Map<String, ({String ip, String nombre})> wifi = {};

  File? archivo; // null en las pruebas: no se guarda

  Calidad? get calidad =>
      Calidad.values.where((c) => c.ladoCorto == ladoCorto && c.fps == fps && c.bitrate == bitrate).firstOrNull;

  static File porDefecto() => File('${Platform.environment['APPDATA']}\\HF Mirror\\ajustes.json');

  void cargar(File f) {
    archivo = f;
    try {
      _leer(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>);
    } catch (_) {
      // No existe o está dañado: quedan los valores normales.
    }
  }

  void _leer(Map<String, dynamic> j) {
    bool b(String k, bool d) => j[k] is bool ? j[k] as bool : d;
    int n(String k, int d, List<int> validos) => validos.contains(j[k]) ? j[k] as int : d;
    ladoCorto = n('ladoCorto', ladoCorto, resoluciones);
    fps = n('fps', fps, cuadros);
    bitrate = n('bitrate', bitrate, bitrates);
    h265 = b('h265', h265);
    mkv = b('mkv', mkv);
    if (j['carpeta'] is String) carpeta = j['carpeta'] as String;
    toques = b('toques', toques);
    audio = b('audio', audio);
    controlar = b('controlar', controlar);
    portapapeles = b('portapapeles', portapapeles);
    apagar = b('apagar', apagar);
    despierto = b('despierto', despierto);
    historial = b('historial', historial);
    abrirAlConectar = b('abrirAlConectar', abrirAlConectar);
    encima = b('encima', encima);
    conWindows = b('conWindows', conWindows);
    buscarVersion = b('buscarVersion', buscarVersion);
    idioma = Idioma.values.where((i) => i.name == j['idioma']).firstOrNull ?? idioma;
    final l = j['atajos'];
    if (l is List && l.length == Accion.values.length && l.every((x) => x is int)) {
      final c = l.cast<int>();
      if (Accion.values.every((a) => errorAtajo(c[a.index], a, c) == null)) atajos = [...c];
    }
    final w = j['wifi'];
    if (w is Map) {
      for (final e in w.entries) {
        final v = e.value;
        if (v is Map && v['ip'] is String && esIp(v['ip'] as String)) {
          wifi['${e.key}'] = (ip: v['ip'] as String, nombre: '${v['nombre'] ?? ''}');
        }
      }
    }
  }

  static const resoluciones = [720, 1080, 1440, 0], cuadros = [30, 60, 90, 120];
  static const bitrates = [2000000, 5000000, 8000000, 12000000, 16000000, 24000000];
  static bool esIp(String s) => RegExp(r'^\d{1,3}(\.\d{1,3}){3}$').hasMatch(s);

  void guardar() {
    final f = archivo;
    if (f == null) return;
    try {
      f.parent.createSync(recursive: true);
      // Primero a otro archivo: si el PC se apaga a mitad, el anterior queda sano.
      final nuevo = File('${f.path}.nuevo');
      nuevo.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'ladoCorto': ladoCorto, 'fps': fps, 'bitrate': bitrate, 'h265': h265, 'mkv': mkv, 'carpeta': carpeta, //
          'toques': toques, 'audio': audio, 'controlar': controlar, 'portapapeles': portapapeles,
          'apagar': apagar, 'despierto': despierto, 'historial': historial,
          'abrirAlConectar': abrirAlConectar,
          'encima': encima,
          'conWindows': conWindows,
          'buscarVersion': buscarVersion,
          'atajos': atajos,
          'idioma': idioma.name,
          'wifi': {
            for (final e in wifi.entries) e.key: {'ip': e.value.ip, 'nombre': e.value.nombre},
          },
        }),
        flush: true,
      );
      nuevo.renameSync(f.path);
    } on FileSystemException {
      // Disco lleno o sin permiso: los ajustes valen hasta cerrar.
    }
  }
}
