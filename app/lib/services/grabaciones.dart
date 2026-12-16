import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:hf_core/hf_core.dart';

class Grabacion {
  Grabacion(this.ruta, this.fecha, this.bytes);
  final String ruta;
  final DateTime fecha;
  final int bytes;
  int ms = 0, ancho = 0, alto = 0;
  ui.Image? mini;

  String get nombre => ruta.split(r'\').last.replaceAll(RegExp(r'\.(mp4|mkv)$', caseSensitive: false), '');
  String get duracion {
    final s = (ms / 1000).round();
    String d(int n) => n.toString().padLeft(2, '0');
    return s >= 3600 ? '${s ~/ 3600}:${d(s ~/ 60 % 60)}:${d(s % 60)}' : '${d(s ~/ 60)}:${d(s % 60)}';
  }

  String get detalle {
    final mb = bytes / 1048576;
    final peso = mb >= 1024
        ? '${(mb / 1024).toStringAsFixed(1)} GB'
        : mb >= 10
        ? '${mb.round()} MB'
        : '${mb.toStringAsFixed(1)} MB';
    final corto = ancho < alto ? ancho : alto;
    return [if (corto > 0) '${corto}p', peso].join(' · ');
  }
}

/// Videos guardados en la carpeta Videos\HF Mirror.
class Grabaciones extends ChangeNotifier {
  String carpeta = '';
  List<Grabacion> lista = [];
  bool _leyendo = false, _otraVez = false;

  Future<void> cargar() async {
    if (_leyendo) {
      _otraVez = true;
      return;
    }
    _leyendo = true;
    try {
      if (carpeta.isEmpty) carpeta = await HfCore.carpetaVideos();
      final previas = {for (final g in lista) '${g.ruta}|${g.bytes}': g};
      final nuevas = <Grabacion>[];
      await for (final f in Directory(carpeta).list()) {
        if (f is! File || !RegExp(r'\.(mp4|mkv)$', caseSensitive: false).hasMatch(f.path)) continue;
        final s = await f.stat();
        final g = Grabacion(f.path, s.modified, s.size);
        nuevas.add(previas['${g.ruta}|${g.bytes}'] ?? g);
      }
      nuevas.sort((a, b) => b.fecha.compareTo(a.fecha));
      lista = nuevas;
      notifyListeners();
      for (final g in nuevas.where((g) => g.ms == 0)) {
        await _datos(g);
      }
    } catch (e) {
      debugPrint('Grabaciones: $e');
    } finally {
      _leyendo = false;
      if (_otraVez) {
        _otraVez = false;
        unawaited(cargar());
      }
    }
  }

  Future<void> _datos(Grabacion g) async {
    final d = await HfCore.infoVideo(g.ruta);
    g.ms = d['ms'] as int;
    g.ancho = d['ancho'] as int;
    g.alto = d['alto'] as int;
    final w = d['miniAncho'] as int, h = d['miniAlto'] as int;
    if (w > 0 && h > 0) {
      final c = Completer<ui.Image>();
      ui.decodeImageFromPixels(d['mini'] as Uint8List, w, h, ui.PixelFormat.bgra8888, c.complete);
      g.mini = await c.future;
    }
    notifyListeners();
  }

  void reproducir(Grabacion g) => Process.start('explorer.exe', [g.ruta]);
  void abrirCarpeta() => Process.start('explorer.exe', [carpeta]);
}
