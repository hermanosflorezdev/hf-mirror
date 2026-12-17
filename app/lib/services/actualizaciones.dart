import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:pub_semver/pub_semver.dart';

import '../l10n/idioma.dart';

/// Igual que en pubspec.yaml (lo revisa una prueba).
const versionApp = '1.1.0';

class NuevaVersion {
  NuevaVersion(this.version, this.url, this.sha256, this.obligatoria, this.notas);
  final Version version;
  final Uri url;
  final String sha256, notas;
  final bool obligatoria;

  /// Devuelve null si los datos no sirven o no hay nada nuevo.
  static NuevaVersion? leer(String json, {String actual = versionApp, bool Function(Uri)? permitida}) {
    try {
      final j = jsonDecode(json) as Map<String, dynamic>;
      final v = Version.parse(j['version'] as String), u = Uri.parse(j['url'] as String);
      final h = (j['sha256'] as String).toLowerCase();
      if (v <= Version.parse(actual) || !(permitida ?? propia)(u) || !RegExp(r'^[0-9a-f]{64}$').hasMatch(h)) {
        return null;
      }
      return NuevaVersion(v, u, h, j['obligatoria'] == true, '${j['notas'] ?? ''}');
    } catch (_) {
      return null;
    }
  }

  /// Solo se descarga de nuestro sitio y cifrado.
  static bool propia(Uri u) =>
      u.scheme == 'https' && (u.host == 'hermanosflorez.com' || u.host.endsWith('.hermanosflorez.com'));
}

enum EstadoAct { nada, hay, descargando, lista, error }

/// Única conexión a internet de la app. Sin internet no muestra nada.
class Actualizaciones extends ChangeNotifier {
  Actualizaciones({Uri? origen, this.actual = versionApp, bool Function(Uri)? permitida})
    : origen = origen ?? Uri.parse('https://hermanosflorez.com/hfmirror/version.json'),
      _permitida = permitida ?? NuevaVersion.propia;
  final Uri origen;
  final String actual;
  final bool Function(Uri) _permitida;

  EstadoAct estado = EstadoAct.nada;
  NuevaVersion? nueva;
  double avance = 0;
  String error = '';
  File? instalador;
  Timer? _reloj;
  HttpClient? _cliente;
  bool _buscando = false;

  void empezar() {
    _reloj ??= Timer.periodic(const Duration(hours: 24), (_) => buscar());
    unawaited(buscar());
  }

  void parar() {
    _reloj?.cancel();
    _reloj = null;
  }

  @override
  void dispose() {
    parar();
    _cliente?.close(force: true);
    super.dispose();
  }

  Future<HttpClientResponse> _pedir(HttpClient c, Uri u) async {
    final r = await (await c.getUrl(u)).close().timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw const HttpException('Respuesta inesperada');
    for (final x in r.redirects) {
      if (!_permitida(u.resolveUri(x.location))) throw const HttpException('Redirección a otro sitio');
    }
    return r;
  }

  HttpClient _nuevoCliente() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'HFMirror';

  /// true si se pudo consultar.
  Future<bool> buscar() async {
    if (_buscando || estado == EstadoAct.descargando || estado == EstadoAct.lista) return true;
    _buscando = true;
    final c = _nuevoCliente();
    try {
      final b = BytesBuilder(copy: false);
      await for (final x in (await _pedir(c, origen)).timeout(const Duration(seconds: 20))) {
        b.add(x);
        if (b.length > 65536) return false;
      }
      nueva = NuevaVersion.leer(utf8.decode(b.takeBytes()), actual: actual, permitida: _permitida);
      estado = nueva == null ? EstadoAct.nada : EstadoAct.hay;
      notifyListeners();
      return true;
    } catch (_) {
      return false; // sin internet o el sitio no responde
    } finally {
      _buscando = false;
      c.close(force: true);
    }
  }

  /// Descarga y comprueba el instalador. Queda en [instalador].
  Future<bool> descargar() async {
    final n = nueva;
    if (n == null || estado == EstadoAct.descargando) return false;
    estado = EstadoAct.descargando;
    avance = 0;
    error = '';
    notifyListeners();
    final c = _cliente = _nuevoCliente();
    // Carpeta nueva con nombre al azar: nadie puede dejar ahí otro archivo antes.
    final dir = await Directory.systemTemp.createTemp('hfmirror-');
    final f = File('${dir.path}\\HFMirror-Setup-${n.version}.exe');
    try {
      final r = await _pedir(c, n.url);
      final out = f.openWrite();
      var hecho = 0, ultimo = DateTime(0);
      try {
        await for (final x in r.timeout(const Duration(seconds: 60))) {
          out.add(x);
          hecho += x.length;
          if (hecho > 600 << 20) throw const HttpException('Archivo demasiado grande');
          if (r.contentLength > 0) avance = hecho / r.contentLength;
          final ya = DateTime.now();
          if (ya.difference(ultimo).inMilliseconds > 150) {
            ultimo = ya;
            notifyListeners();
          }
        }
      } finally {
        await out.close();
      }
      // Se revisa el archivo ya guardado.
      if ('${await sha256.bind(f.openRead()).first}' != n.sha256) {
        throw FormatException(tr('El archivo llegó dañado. Inténtalo otra vez.'));
      }
      instalador = f;
      estado = EstadoAct.lista;
      return true;
    } catch (e) {
      error = e is FormatException
          ? e.message
          : e is FileSystemException
          ? tr('No se pudo guardar el archivo. Revisa el espacio del disco.')
          : tr('No se pudo descargar. Revisa tu internet e inténtalo otra vez.');
      estado = EstadoAct.error;
      try {
        await dir.delete(recursive: true);
      } on FileSystemException {
        // Windows la limpia después.
      }
      return false;
    } finally {
      _cliente = null;
      c.close(force: true);
      if (hasListeners) notifyListeners();
    }
  }

  Future<void> instalar() async {
    final f = instalador;
    if (f != null) {
      await Process.start(f.path, ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'], mode: ProcessStartMode.detached);
    }
  }
}
