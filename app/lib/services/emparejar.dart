import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../l10n/idioma.dart';
import 'adb.dart';

enum PasoQr { esperando, vinculando, conectando, listo, error }

class ServicioMdns {
  ServicioMdns(this.nombre, this.tipo, this.ip, this.puerto);
  final String nombre, tipo, ip;
  final int puerto;
  String get destino => '$ip:$puerto';
}

List<ServicioMdns> leerMdns(String s) => [
  for (final m in RegExp(r'^(\S+)\s+(_adb[\w-]*\._tcp)\.?\s+(\d+\.\d+\.\d+\.\d+):(\d+)', multiLine: true).allMatches(s))
    ServicioMdns(m[1]!, m[2]!, m[3]!, int.parse(m[4]!)),
];

/// Vincula un teléfono sin cable con la «Depuración inalámbrica» de Android 11+.
/// Todo ocurre en la red local.
class Emparejador {
  Emparejador(this.alCambiar) {
    final r = Random.secure();
    String azar(int n) => List.generate(n, (_) => 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'[r.nextInt(32)]).join();
    nombre = 'hfmirror-${azar(8)}';
    _clave = azar(12);
  }
  final void Function() alCambiar;
  late final String nombre, _clave;
  PasoQr paso = PasoQr.esperando;
  String error = '';
  Timer? _reloj;
  bool _ocupado = false, _cerrado = false;

  /// Lo que lee la cámara del teléfono.
  String get textoQr => 'WIFI:T:ADB;S:$nombre;P:$_clave;;';

  void empezar() => _reloj = Timer.periodic(const Duration(seconds: 1), (_) => _mirar());
  void cerrar() {
    _cerrado = true;
    _reloj?.cancel();
  }

  static Future<String> _adb(List<String> a, {int segundos = 15}) async {
    Process? p;
    try {
      p = await Process.start(Adb.exe, a);
      final s = Future.wait([
        p.stdout.transform(systemEncoding.decoder).join(),
        p.stderr.transform(systemEncoding.decoder).join(),
      ]);
      return (await s.timeout(Duration(seconds: segundos))).join('\n');
    } catch (_) {
      p?.kill();
      return '';
    }
  }

  void _poner(PasoQr p, [String e = '']) {
    paso = p;
    error = e;
    if (!_cerrado) alCambiar();
  }

  Future<void> _mirar() async {
    if (_ocupado || _cerrado) return;
    _ocupado = true;
    try {
      final l = leerMdns(await _adb(['mdns', 'services']));
      final s = l.where((x) => x.nombre == nombre && x.tipo.contains('pairing')).firstOrNull;
      if (s != null && !_cerrado) {
        _reloj?.cancel();
        await _vincular(s.destino, _clave);
      }
    } finally {
      _ocupado = false;
    }
  }

  /// Con los datos que muestra «Vincular con código» en el teléfono.
  Future<void> conCodigo(String destino, String codigo) async {
    final m = RegExp(r'^(\d{1,3}(?:\.\d{1,3}){3}):(\d{2,5})$').firstMatch(destino.trim());
    if (m == null) return _poner(PasoQr.error, tr('Escribe la dirección completa, por ejemplo 192.168.0.10:37123.'));
    if (!RegExp(r'^\d{6}$').hasMatch(codigo.trim())) return _poner(PasoQr.error, tr('El código tiene 6 números.'));
    _reloj?.cancel();
    await _vincular(destino.trim(), codigo.trim());
  }

  Future<void> _vincular(String destino, String clave) async {
    _poner(PasoQr.vinculando);
    final s = await _adb(['pair', destino, clave], segundos: 25);
    if (_cerrado) return;
    if (!s.contains('Successfully paired')) {
      return _poner(
        PasoQr.error,
        tr('No se pudo vincular. Revisa que el PC y el teléfono estén en la misma red Wi-Fi.'),
      );
    }
    _poner(PasoQr.conectando);
    final ip = destino.split(':').first;
    final guid = RegExp(r'guid=(\S+?)\]').firstMatch(s)?[1];
    for (var i = 0; i < 12 && !_cerrado; i++) {
      final l = leerMdns(await _adb(['mdns', 'services']));
      final c = l
          .where((x) => x.tipo.contains('connect') && (guid != null ? x.nombre.startsWith(guid) : x.ip == ip))
          .firstOrNull;
      // adb suele conectarse solo después de vincular.
      final d = await _adb(['devices']);
      if (RegExp(
        '^(${[if (guid != null) RegExp.escape(guid), RegExp.escape(ip)].join('|')})\\S*\\s+device',
        multiLine: true,
      ).hasMatch(d)) {
        return _poner(PasoQr.listo);
      }
      if (c != null && (await _adb(['connect', c.destino])).contains('connected to')) return _poner(PasoQr.listo);
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!_cerrado) {
      _poner(PasoQr.error, tr('Quedó vinculado, pero no se pudo conectar. Apaga y enciende «Depuración inalámbrica».'));
    }
  }
}
