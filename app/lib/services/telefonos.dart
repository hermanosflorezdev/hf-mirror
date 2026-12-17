import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hf_core/hf_core.dart';

import '../l10n/idioma.dart';
import 'actualizaciones.dart';
import 'adb.dart';
import 'ajustes.dart';
import 'contenido.dart';
import 'grabaciones.dart';
import 'transferencias.dart';

export 'ajustes.dart' show Calidad;

class Copia {
  Copia(this.texto, this.delPc, [this.origen = '']) : hora = DateTime.now();
  final String texto;
  final bool delPc;
  final String origen; // nombre del teléfono
  final DateTime hora;
  bool get enlace => RegExp(r'^https?://\S+$').hasMatch(texto.trim());
}

class Telefono {
  Telefono(this.serial);
  final String serial;
  String estado = '', modelo = '';
  String? nombre, android, bateria;
  int ancho = 0, alto = 0;
  String sesion = 'cerrado', detalle = '', aviso = '';
  bool grabando = false, grabarAlAbrir = false;
  double? fps, latencia;
  bool permiteControl = true; // Xiaomi pide un permiso aparte
  String hw = ''; // serial de fábrica: el mismo por USB y por Wi-Fi
  bool capturarAlAbrir = false;
  bool listo = false; // ya se pidió su información

  bool get wifi => RegExp(r'^\d+\.\d+\.\d+\.\d+:\d+$|_adb-tls-connect\._tcp').hasMatch(serial);
  bool get conectado => estado == 'device';
  bool get abierto => sesion != 'cerrado';
  String get titulo => nombre ?? (modelo.isEmpty ? serial : modelo.replaceAll('_', ' '));
}

/// Estado de los teléfonos. Todo es local: adb por USB y el núcleo C++.
class Telefonos extends ChangeNotifier {
  Telefonos([Ajustes? a]) : ajustes = a ?? Ajustes() {
    HfCore.eventos.listen(_evento);
    _reloj = Timer.periodic(const Duration(seconds: 30), (_) {
      for (final t in lista.where((t) => t.conectado)) {
        _info(t);
      }
      _buscarWifi();
    });
  }

  /// Se llama una vez al abrir la app.
  Future<void> empezar() async {
    _anotarAbiertos();
    await _aplicarComunes();
    await HfCore.bandeja(ajustes.conWindows, registrar: ajustes.conWindows);
    if (ajustes.buscarVersion) actualizaciones.empezar();
    unawaited(_buscarWifi());
  }

  final Ajustes ajustes;
  final actualizaciones = Actualizaciones();

  final lista = <Telefono>[];
  Calidad? get calidad => ajustes.calidad;
  bool get controlar => ajustes.controlar;
  bool get apagarPantalla => ajustes.apagar;
  bool get portapapeles => ajustes.portapapeles;
  bool get guardarHistorial => ajustes.historial;
  bool get mostrarToques => ajustes.toques;
  final grabaciones = Grabaciones();
  final transferencias = Transferencias();
  String carpetaPc = '';
  final carpetasTel = <String, String>{};
  final medios = <String, List<Medio>>{};
  final _minis = <String, Miniaturas>{};
  Miniaturas miniaturas(String serial) => _minis.putIfAbsent(serial, () => Miniaturas(serial));
  late final _avisos = AvisosVentana(transferencias);
  final historial = <Copia>[]; // solo en memoria
  void Function()? alPedirAjustes, alMostrar;
  String? elegido; // teléfono que muestra la ventana principal
  late final Timer _reloj;
  final _abiertosSolos = <String>{};
  final _reabrir = <String>{};
  final _recuperar = <String>{}; // ventanas que estaban abiertas antes de un cierre inesperado
  String? _anotados;

  /// Teléfonos con su ventana abierta. Se lee si la app tuvo que abrirse de nuevo tras un fallo.
  static File get _archivoAbiertos => File('${Platform.environment['APPDATA']}\\HF Mirror\\abiertos.txt');
  String _clave(Telefono t) => t.hw.isEmpty ? t.serial : t.hw;

  void _anotarAbiertos() {
    final texto = {
      for (final t in lista)
        if (t.abierto) _clave(t),
    }.join('\n');
    if (texto == _anotados) return;
    _anotados = texto;
    try {
      _archivoAbiertos
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(texto);
    } on FileSystemException {
      // sin este archivo solo se pierde la reapertura automática
    }
  }

  /// La app se cerró por un fallo: al reconectar, vuelve a abrir las ventanas que había.
  void recuperar() {
    try {
      _recuperar.addAll(_archivoAbiertos.readAsLinesSync().map((x) => x.trim()).where((x) => x.isNotEmpty));
    } on FileSystemException {
      // no había ventanas abiertas
    }
  }

  Telefono? get actual {
    final v = visibles;
    return v.where((t) => t.serial == elegido && (t.conectado || t.abierto)).firstOrNull ??
        v.where((t) => t.conectado).firstOrNull ??
        v.firstOrNull;
  }

  /// Un teléfono por USB y Wi-Fi a la vez se muestra una sola vez.
  List<Telefono> get visibles => [
    for (final t in lista)
      if (!(t.wifi && !t.conectado && !t.abierto) && !_gemelos(t).any((g) => _mejor(g, t))) t,
  ];
  List<Telefono> get conectados => [
    for (final t in visibles)
      if (t.conectado || t.abierto) t,
  ];
  bool _mejor(Telefono a, Telefono b) =>
      _orden(a) != _orden(b) ? _orden(a) > _orden(b) : lista.indexOf(a) < lista.indexOf(b);
  Iterable<Telefono> _gemelos(Telefono t) => lista.where((g) => g != t && g.hw.isNotEmpty && g.hw == t.hw);
  int _orden(Telefono t) => (t.abierto ? 4 : 0) + (t.conectado ? 2 : 0) + (t.wifi ? 0 : 1);

  void elegir(Telefono t) {
    elegido = t.serial;
    notifyListeners();
  }

  @override
  void dispose() {
    _reloj.cancel();
    actualizaciones.dispose();
    super.dispose();
  }

  static String get _adb => Adb.exe;

  Future<String> _correr(List<String> args) async {
    try {
      final r = await Process.run(_adb, args).timeout(const Duration(seconds: 8));
      return r.exitCode == 0 ? r.stdout as String : '';
    } catch (_) {
      return ''; // teléfono desconectado a mitad de camino
    }
  }

  Future<void> buscarDeNuevo() async {
    await _correr(['reconnect', 'offline']);
    await _buscarWifi();
  }

  void _evento(Map<Object?, Object?> e) {
    final registro = Platform.environment['HF_LOG']; // solo para pruebas
    if (registro != null) {
      final v = e['tipo'] == 'portapapeles' ? {...e, 'texto': (e['texto'] as String).length} : e;
      File(registro).writeAsStringSync('${DateTime.now().toIso8601String()} $v\n', mode: FileMode.append);
    }
    final t = lista.where((x) => x.serial == e['serial']).firstOrNull;
    switch (e['tipo']) {
      case 'dispositivos':
        _dispositivos((e['lista'] as List).cast<Map<Object?, Object?>>());
      case 'portapapeles':
        if (guardarHistorial) {
          final c = Copia(e['texto'] as String, e['origen'] == 'pc', t?.titulo ?? '');
          // Lo copiado en un teléfono pasa por el PC hacia los demás: no es otra copia.
          if (c.delPc &&
              historial.any((x) => !x.delPc && x.texto == c.texto && c.hora.difference(x.hora).inSeconds < 5)) {
            break;
          }
          historial.removeWhere((x) => x.texto == c.texto && x.delPc == c.delPc);
          historial.insert(0, c);
          if (historial.length > 50) historial.removeLast();
        }
      case 'soltar':
        _avisos.t.enviar(e['serial'] as String, (e['detalle'] as String).split('\n'));
      case 'toques':
        ajustes.toques = e['detalle'] == '1';
        ajustes.guardar();
      case 'app':
        alMostrar?.call();
      case 'grabacion':
        _grabacion(t, e['estado'] as String, e['detalle'] as String);
      case 'fps':
        t?.fps = e['valor'] as double;
      case 'lat':
        t?.latencia = e['valor'] as double;
      case 'sesion':
        if (e['estado'] == 'ajustes') {
          alPedirAjustes?.call();
        } else if (t != null) {
          t.sesion = e['estado'] as String;
          t.detalle = e['detalle'] as String;
          if (t.sesion == 'conectado' && t.grabarAlAbrir) {
            t.grabarAlAbrir = false;
            HfCore.grabar(t.serial, true);
          }
          if (t.sesion == 'conectado' && t.capturarAlAbrir) {
            t.capturarAlAbrir = false;
            HfCore.capturar(t.serial);
          }
          if (t.sesion == 'cerrado' || t.sesion == 'error') t.grabarAlAbrir = t.capturarAlAbrir = false;
          if (t.sesion != 'conectado') t.fps = t.latencia = null;
          if (t.sesion == 'cerrado') {
            final otro = _despues.remove(t.serial);
            if (otro != null && otro.conectado) abrir(otro);
            if (_reabrir.remove(t.serial) && t.conectado) abrir(t);
          }
          _anotarAbiertos();
        }
    }
    notifyListeners();
  }

  void _grabacion(Telefono? t, String estado, String detalle) {
    if (estado == 'archivo') grabaciones.cargar();
    if (t == null) return;
    switch (estado) {
      case 'preparando':
        t.grabando = true;
        t.aviso = '';
      case 'grabando_sin_audio':
        t.aviso = tr('Se está grabando sin sonido: el teléfono no entregó el audio.');
      case 'error':
        t.aviso = detalle;
      case 'fin':
        t.grabando = false;
        if (_alTerminarGrabacion.remove(t.serial)) _reabrirVentana(t);
    }
  }

  Future<void> grabar(Telefono t) async {
    if (t.grabando) return HfCore.grabar(t.serial, false);
    if (t.sesion == 'conectado') return HfCore.grabar(t.serial, true);
    t.grabarAlAbrir = true;
    await abrir(t);
  }

  void _dispositivos(List<Map<Object?, Object?>> nuevos) {
    // Un teléfono con su ventana abierta se conserva aunque se suelte el cable.
    for (final t in lista) {
      if (nuevos.any((n) => n['serial'] == t.serial)) continue;
      t.estado = 'desconectado';
      t.listo = false;
    }
    lista.removeWhere((t) => t.estado == 'desconectado' && !t.abierto);
    for (final n in nuevos) {
      final serial = n['serial'] as String;
      var t = lista.where((x) => x.serial == serial).firstOrNull;
      if (t == null) lista.add(t = Telefono(serial));
      t.estado = n['estado'] as String;
      if ((n['modelo'] as String).isNotEmpty) t.modelo = n['modelo'] as String;
      if (t.conectado && !t.listo) _preparar(t);
    }
    for (final t in lista.where((t) => t.abierto && !t.conectado)) {
      Timer(const Duration(seconds: 3), () => _pasarAlOtro(t));
    }
  }

  Future<void> _preparar(Telefono t) async {
    t.listo = true;
    await _info(t);
    // La ventana aparece sola la primera vez que el teléfono queda listo.
    final abre = t.conectado && _abiertosSolos.add(_clave(t));
    final estaba = _recuperar.remove(_clave(t)) | _recuperar.remove(t.serial);
    if (t.conectado && (estaba || abre && ajustes.abrirAlConectar) && !_gemelos(t).any((g) => g.abierto)) {
      await abrir(t);
    }
    await _actualizarIp(t);
  }

  /// Se soltó el cable: si el mismo teléfono sigue por Wi-Fi, la ventana pasa allí (y al revés).
  void _pasarAlOtro(Telefono t) {
    if (!t.abierto || t.conectado) return;
    final otro = _gemelos(t).where((g) => g.conectado).firstOrNull;
    if (otro == null) return;
    if (!otro.abierto) _despues[t.serial] = otro;
    HfCore.cerrar(t.serial);
  }

  final _despues = <String, Telefono>{};
  final _alTerminarGrabacion = <String>{};

  /// Los cambios de video necesitan abrir la ventana otra vez. Si está grabando, espera.
  void _reabrirVentana(Telefono t) {
    if (!t.abierto) return;
    if (t.grabando) {
      _alTerminarGrabacion.add(t.serial);
      HfCore.aviso(t.serial, tr('El cambio se aplica al terminar la grabación'));
      return;
    }
    _reabrir.add(t.serial);
    HfCore.cerrar(t.serial);
  }

  // ---- Wi-Fi local

  Future<String> _ip(Telefono t) async {
    final s = await Adb.shell(t.serial, 'ip -f inet addr show wlan0', segundos: 8);
    return RegExp(r'inet (\d+\.\d+\.\d+\.\d+)').firstMatch(s)?[1] ?? '';
  }

  Future<bool> _conectar(String ip) async => (await _correr(['connect', '$ip:5555'])).contains('connected to');

  bool tieneWifi(Telefono t) => ajustes.wifi.containsKey(t.hw);

  /// Devuelve el motivo si no se pudo.
  Future<String?> activarWifi(Telefono t) async {
    if (t.hw.isEmpty) return tr('Espera un momento a que el teléfono termine de conectarse.');
    if (t.grabando) return tr('Detén la grabación primero.');
    if (transferencias.lista.any((x) => x.serial == t.serial && x.activa)) {
      return tr('Espera a que terminen las copias.');
    }
    final ip = await _ip(t);
    if (ip.isEmpty) return tr('El teléfono no está en una red Wi-Fi. Conéctalo a la misma red del PC.');
    await _correr(['-s', t.serial, 'tcpip', '5555']);
    for (var i = 0; i < 6; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      if (!await _conectar(ip)) continue;
      ajustes.wifi[t.hw] = (ip: ip, nombre: t.titulo);
      ajustes.guardar();
      notifyListeners();
      return null;
    }
    await _correr(['-s', t.serial, 'usb']);
    return tr('El PC no pudo llegar al teléfono. Revisa que estén en la misma red y que el router no los aísle.');
  }

  Future<void> desactivarWifi(String hw) async {
    final w = ajustes.wifi.remove(hw);
    ajustes.guardar();
    notifyListeners();
    if (w == null) return;
    final s = '${w.ip}:5555';
    // Se cierra el puerto en el teléfono y se olvida la conexión.
    final t = lista.where((t) => t.hw == hw && t.conectado).firstOrNull;
    if (t != null) await _correr(['-s', t.serial, 'usb']);
    await _correr(['disconnect', s]);
  }

  bool _buscandoWifi = false;
  Future<void> _buscarWifi() async {
    if (_buscandoWifi) return;
    _buscandoWifi = true;
    try {
      for (final e in ajustes.wifi.entries.toList()) {
        if (lista.any((t) => t.hw == e.key && t.conectado)) continue;
        final s = '${e.value.ip}:5555';
        if (lista.any((t) => t.serial == s && !t.conectado)) await _correr(['disconnect', s]);
        await _conectar(e.value.ip);
      }
    } finally {
      _buscandoWifi = false;
    }
  }

  /// El router puede dar otra IP: se actualiza al conectar el cable.
  Future<void> _actualizarIp(Telefono t) async {
    final w = ajustes.wifi[t.hw];
    if (w == null || t.wifi) return;
    final ip = await _ip(t);
    if (ip.isEmpty) return;
    if (ip != w.ip) {
      ajustes.wifi[t.hw] = (ip: ip, nombre: w.nombre);
      ajustes.guardar();
    }
    if (!_gemelos(t).any((g) => g.conectado)) await _conectar(ip);
  }

  // ---- Ajustes

  Future<void> _aplicarComunes() async {
    grabaciones.carpeta = await HfCore.ajustes(
      carpeta: ajustes.carpeta,
      mkv: ajustes.mkv,
      atajos: ajustes.atajos,
      idioma: idiomaActivo,
    );
    unawaited(grabaciones.cargar());
  }

  /// Cambia ajustes comunes: carpeta, formato y atajos.
  Future<void> cambiarComunes(void Function(Ajustes) f) async {
    f(ajustes);
    ajustes.guardar();
    notifyListeners();
    await _aplicarComunes();
    notifyListeners();
  }

  /// Cambia el video: las ventanas abiertas se abren otra vez.
  void cambiarVideo(void Function(Ajustes) f) {
    f(ajustes);
    ajustes.guardar();
    for (final t in lista) {
      _reabrirVentana(t);
    }
    notifyListeners();
  }

  /// Cambia el idioma de toda la app y de las ventanas de los teléfonos.
  Future<void> cambiarIdioma(Idioma i) async {
    ajustes.idioma = i;
    ajustes.guardar();
    ponerIdioma(i);
    notifyListeners();
    await _aplicarComunes();
  }

  void cambiarBuscarVersion(bool v) {
    ajustes.buscarVersion = v;
    ajustes.guardar();
    v ? actualizaciones.empezar() : actualizaciones.parar();
    notifyListeners();
  }

  void cambiarInicio(bool v) {
    ajustes.conWindows = v;
    ajustes.guardar();
    HfCore.bandeja(v, registrar: true);
    notifyListeners();
  }

  Future<void> capturar(Telefono t) async {
    if (t.sesion == 'conectado') return HfCore.capturar(t.serial);
    t.capturarAlAbrir = true;
    await abrir(t);
  }

  /// Datos para «Info del teléfono».
  Future<List<(String, String)>> detalles(Telefono t) async {
    final s = await Adb.shell(
      t.serial,
      'dumpsys battery; echo @@; df -k /data | tail -1; echo @@; getprop ro.build.version.security_patch; echo @@; '
      'pm list packages -3 | wc -l; echo @@; grep MemTotal /proc/meminfo; echo @@; getprop ro.product.model; echo @@; '
      'getprop ro.product.manufacturer; echo @@; cat /proc/uptime',
      segundos: 15,
    );
    return leerDetalles(t, s);
  }

  static List<(String, String)> leerDetalles(Telefono t, String s) {
    final p = s.split('@@').map((x) => x.trim()).toList();
    if (p.length < 8) return [];
    String? dato(String k) => RegExp('^\\s*$k: *(-?\\d+)', multiLine: true).firstMatch(p[0])?[1];
    final temp = int.tryParse(dato('temperature') ?? '');
    final carga = switch (dato('status')) {
      '2' => tr(' · cargando'),
      '5' => tr(' · llena'),
      _ => '',
    };
    final d = p[1].split(RegExp(r'\s+'));
    final total = d.length > 3 ? int.tryParse(d[1]) : null, libre = d.length > 3 ? int.tryParse(d[3]) : null;
    final ram = int.tryParse(RegExp(r'(\d+)').firstMatch(p[4])?[1] ?? '');
    final horas = (double.tryParse(p[7].split(' ').first) ?? -1) / 3600;
    return [
      (tr('Modelo'), [if (p[6].isNotEmpty) p[6], if (p[5].isNotEmpty) p[5]].join(' · ')),
      if (t.android != null) ('Android', t.android!),
      if (p[2].isNotEmpty) (tr('Parche de seguridad'), p[2]),
      if (dato('level') != null) (tr('Batería'), '${dato('level')} %$carga'),
      if (temp != null) (tr('Temperatura'), '${decimal(temp / 10, 1)} °C'),
      if (total != null && libre != null)
        (
          tr('Almacenamiento'),
          tr('{libre} libres de {total}', {'libre': tamano(libre * 1024), 'total': tamano(total * 1024)}),
        ),
      if (ram != null) (tr('Memoria'), tamano(ram * 1024)),
      if (t.ancho > 0) (tr('Pantalla'), '${t.ancho} × ${t.alto}'),
      if (int.tryParse(p[3]) != null) (tr('Apps instaladas'), p[3]),
      if (horas >= 0)
        (tr('Encendido hace'), horas < 48 ? '${horas.floor()} h' : tr('{n} días', {'n': (horas / 24).floor()})),
      (
        tr('Conexión'),
        t.wifi ? tr('Wi-Fi local') + (t.serial.contains(':') ? ' (${t.serial.split(':').first})' : '') : 'USB',
      ),
    ];
  }

  Future<void> _info(Telefono t) async {
    final s = await _correr([
      '-s',
      t.serial,
      'shell',
      'getprop ro.product.marketname; echo @; getprop ro.product.model; echo @; '
          'getprop ro.build.version.release; echo @; wm size; echo @; dumpsys battery; echo @; '
          'getprop ro.product.manufacturer; getprop persist.security.adbinput; echo @; getprop ro.serialno',
    ]);
    final p = s.split('@');
    if (p.length < 5) {
      t.listo = t.ancho > 0; // se reintenta en la próxima conexión
      return;
    }
    final comercial = p[0].trim(), modelo = p[1].trim();
    t.nombre = comercial.isNotEmpty ? comercial : (modelo.isNotEmpty ? modelo : null);
    t.android = p[2].trim();
    final tam = RegExp(r'(\d+)x(\d+)').allMatches(p[3]).lastOrNull;
    if (tam != null) {
      t.ancho = int.parse(tam[1]!);
      t.alto = int.parse(tam[2]!);
    }
    t.bateria = RegExp(r'^\s*level: (\d+)', multiLine: true).firstMatch(p[4])?[1];
    if (p.length > 5) {
      final m = p[5].trim().split(RegExp(r'\s+'));
      t.permiteControl = m[0].toLowerCase() != 'xiaomi' || (m.length > 1 && m[1] == '1');
    }
    if (p.length > 6) t.hw = p[6].trim();
    notifyListeners();
  }

  /// Aplica los interruptores a las ventanas abiertas.
  void opciones({bool? control, bool? apagar, bool? copiar, bool? toques, bool? audio, bool? encima}) {
    ajustes
      ..controlar = control ?? controlar
      ..apagar = apagar ?? apagarPantalla
      ..portapapeles = copiar ?? portapapeles
      ..toques = toques ?? mostrarToques
      ..audio = audio ?? ajustes.audio
      ..encima = encima ?? ajustes.encima
      ..guardar();
    for (final t in lista.where((t) => t.abierto)) {
      HfCore.opciones(
        t.serial,
        control: controlar,
        apagar: apagarPantalla,
        portapapeles: portapapeles,
        toques: mostrarToques,
        audio: ajustes.audio,
        encima: ajustes.encima,
      );
    }
    notifyListeners();
  }

  void cambiarHistorial(bool v) {
    ajustes.historial = v;
    ajustes.guardar();
    if (!v) historial.clear();
    notifyListeners();
  }

  void borrarHistorial() {
    historial.clear();
    notifyListeners();
  }

  /// scrcpy limita el lado largo; la calidad se define por el lado corto (720p, 1080p).
  int _maxSize(Telefono t) {
    if (ajustes.ladoCorto == 0) return 0;
    if (t.ancho == 0) return ajustes.ladoCorto * 20 ~/ 9;
    final corto = t.ancho < t.alto ? t.ancho : t.alto;
    final largo = t.ancho < t.alto ? t.alto : t.ancho;
    return (ajustes.ladoCorto * largo / corto).round();
  }

  Future<void> abrir(Telefono t) async {
    try {
      await HfCore.abrir(
        t.serial,
        maxSize: _maxSize(t),
        fps: ajustes.fps,
        bitrate: ajustes.bitrate,
        h265: ajustes.h265,
        despierto: ajustes.despierto,
        titulo: t.titulo,
        control: controlar,
        apagar: apagarPantalla,
        portapapeles: portapapeles,
        toques: mostrarToques,
        audio: ajustes.audio,
        encima: ajustes.encima,
      );
    } catch (_) {
      t.detalle = tr('El teléfono no está listo');
      notifyListeners();
    }
  }

  void cambiarCalidad(Calidad c) {
    if (c == calidad) return;
    cambiarVideo(
      (a) => a
        ..ladoCorto = c.ladoCorto
        ..fps = c.fps
        ..bitrate = c.bitrate,
    );
  }
}
