import 'package:flutter/services.dart';

/// Puente con el núcleo C++. Los eventos son mapas con la clave `tipo`:
/// - `dispositivos`: `lista` de `{serial, estado, modelo}`
/// - `sesion`: `serial`, `estado` (conectando, conectado, reconectando, error, ajustes, cerrado), `detalle`
/// - `portapapeles`: `serial`, `origen` (pc, telefono), `texto`
/// - `grabacion`: `serial`, `estado` (preparando, grabando, grabando_sin_audio, archivo, error, fin), `detalle`
/// - `soltar`: `serial`, `detalle` = rutas separadas por saltos de línea
/// - `captura` (`detalle` = ruta) y `toques` (`detalle` = 1 o 0)
/// - `app`: `estado` = mostrar, desde la bandeja
/// - `fps` y `lat` (milisegundos): `serial`, `valor`
class HfCore {
  static const _metodos = MethodChannel('hf_core/metodos');
  static const _eventos = EventChannel('hf_core/eventos');

  static final Stream<Map<Object?, Object?>> eventos =
      _eventos.receiveBroadcastStream().map((e) => e as Map<Object?, Object?>);

  static Future<void> abrir(String serial,
          {int maxSize = 2400, int fps = 60, int bitrate = 8000000, String? titulo,
          bool control = true, bool apagar = false, bool portapapeles = true,
          bool toques = true, bool audio = true, bool h265 = false, bool despierto = false, bool encima = false}) =>
      _metodos.invokeMethod('abrir', {
        'serial': serial, 'maxSize': maxSize, 'fps': fps, 'bitrate': bitrate,
        'control': control, 'apagar': apagar, 'portapapeles': portapapeles,
        'toques': toques, 'audio': audio, 'h265': h265, 'despierto': despierto, 'encima': encima,
        if (titulo != null) 'titulo': titulo,
      });

  static Future<void> opciones(String serial,
          {required bool control, required bool apagar, required bool portapapeles,
          required bool toques, required bool audio, required bool encima}) =>
      _metodos.invokeMethod('opciones',
          {'serial': serial, 'control': control, 'apagar': apagar, 'portapapeles': portapapeles,
           'toques': toques, 'audio': audio, 'encima': encima});

  static Future<void> grabar(String serial, bool activo) =>
      _metodos.invokeMethod('grabar', {'serial': serial, 'activo': activo});

  static Future<void> aviso(String serial, String texto) =>
      _metodos.invokeMethod('aviso', {'serial': serial, 'texto': texto});

  static Future<void> capturar(String serial) => _metodos.invokeMethod('capturar', {'serial': serial});

  /// Ajustes comunes. Devuelve la carpeta donde se guardarán las grabaciones.
  static Future<String> ajustes({required String carpeta, required bool mkv, required List<int> atajos, String idioma = 'es'}) async =>
      (await _metodos.invokeMethod<String>('ajustes', {'carpeta': carpeta, 'mkv': mkv, 'atajos': List<Object>.of(atajos), 'idioma': idioma}))!;

  /// Cierra la app del todo, aunque esté en la bandeja.
  static Future<void> salir() => _metodos.invokeMethod('salir', <String, Object>{});

  static Future<String> elegirCarpeta() async => (await _metodos.invokeMethod<String>('elegirCarpeta', <String, Object>{}))!;

  static Future<List<String>> elegirApk() async =>
      (await _metodos.invokeMethod<List<Object?>>('elegirApk', <String, Object>{}))!.cast<String>();

  /// Ícono de la bandeja; con [registrar], también el arranque con Windows.
  static Future<void> bandeja(bool activo, {bool registrar = false}) =>
      _metodos.invokeMethod('bandeja', {'activo': activo, 'registrar': registrar});

  static Future<String> carpetaDescargas() async =>
      (await _metodos.invokeMethod<Map<Object?, Object?>>('carpetas', <String, Object>{}))!['descargas'] as String;

  static Future<String> carpetaVideos() async =>
      (await _metodos.invokeMethod<Map<Object?, Object?>>('carpetas', <String, Object>{}))!['videos'] as String;

  static Future<Map<Object?, Object?>> infoVideo(String ruta) async =>
      (await _metodos.invokeMethod<Map<Object?, Object?>>('infoVideo', {'ruta': ruta}))!;

  static Future<void> cerrar(String serial) =>
      _metodos.invokeMethod('cerrar', {'serial': serial});
}
