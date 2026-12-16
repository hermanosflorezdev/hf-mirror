import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hf_mirror/services/ajustes.dart';
import 'package:hf_mirror/services/telefonos.dart';
import 'package:hf_mirror/widgets/atajos.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory d;
  setUp(() => d = Directory.systemTemp.createTempSync('hf_ajustes'));
  tearDown(() => d.deleteSync(recursive: true));

  test('se guardan y se leen igual', () {
    final f = File('${d.path}\\x\\ajustes.json');
    Ajustes()
      ..cargar(f)
      ..ladoCorto = 720
      ..h265 = true
      ..carpeta = r'D:\Vídeos ñ'
      ..encima = false
      ..atajos = [0x152, 0x75, 0x148, 0x142, 0x7A]
      ..wifi = {'abc': (ip: '192.168.0.10', nombre: 'POCO')}
      ..guardar();
    final a = Ajustes()..cargar(f);
    expect([a.ladoCorto, a.h265, a.carpeta, a.encima, a.atajos[1]], [720, true, r'D:\Vídeos ñ', false, 0x75]);
    expect(a.wifi['abc']!.ip, '192.168.0.10');
    expect(a.calidad, isNull);
  });

  test('un archivo dañado no impide abrir', () {
    final f = File('${d.path}\\a.json');
    for (final s in ['', '{', '[]', '{"fps":"x","atajos":[1,2],"wifi":{"a":{"ip":"-s x"}},"encima":3}']) {
      f.writeAsStringSync(s);
      final a = Ajustes()..cargar(f);
      expect([a.fps, a.encima, a.wifi.length, a.atajos.first], [60, true, 0, 0x152], reason: s);
    }
  });

  test('atajos', () {
    final l = Ajustes().atajos;
    expect(errorAtajo(0x147, Accion.grabar, l), isNull);
    expect(errorAtajo(0x153, Accion.grabar, l), contains('Captura'));
    expect(errorAtajo(0x143, Accion.grabar, l), isNotNull);
    expect(errorAtajo(0x47, Accion.grabar, l), isNotNull);
    expect(textoAtajo(0x352), 'Ctrl + Shift + R');
    expect(teclaVirtual(LogicalKeyboardKey.f5), 0x74);
    expect(teclaVirtual(LogicalKeyboardKey.keyR), 0x52);
    expect(teclaVirtual(LogicalKeyboardKey.enter), 0);
  });

  test('un teléfono por USB y Wi-Fi se ve una vez', () {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('hf_core/eventos'),
      (_) async => null,
    );
    final s = Telefonos();
    Telefono t(String n, String hw) => Telefono(n)
      ..estado = 'device'
      ..hw = hw;
    final usb = t('ABC', 'ABC'), wifi = t('192.168.0.10:5555', 'ABC'), otro = t('XYZ', 'XYZ');
    s.lista.addAll([wifi, usb, otro]);
    expect(s.visibles, [usb, otro]);
    wifi.sesion = 'conectado';
    expect(s.visibles, [wifi, otro]);
    s.elegir(otro);
    expect(s.actual, otro);
    otro.estado = 'desconectado';
    expect(s.actual, wifi);
    s.dispose();
  });
}
