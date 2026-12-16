import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hf_mirror/services/adb.dart';
import 'package:hf_mirror/services/telefonos.dart';

/// Con un teléfono por cable y en la misma red. La app debe estar cerrada.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('detalles y Wi-Fi: activar y desactivar', () async {
    Adb.otro = r'..\third_party\platform-tools\platform-tools\adb.exe';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('hf_core/eventos'),
      (_) async => null,
    );
    const serial = String.fromEnvironment('SERIAL');
    final s = Telefonos();
    final t = Telefono(serial)
      ..estado = 'device'
      ..hw = serial
      ..android = '16';
    s.lista.add(t);
    for (final d in await s.detalles(t)) {
      // ignore: avoid_print
      print('${d.$1}: ${d.$2}');
    }
    final reloj = Stopwatch()..start();
    expect(await s.activarWifi(t), isNull);
    // ignore: avoid_print
    print('activado en ${reloj.elapsedMilliseconds} ms');
    final ip = s.ajustes.wifi[serial]!.ip;
    expect((await Adb.shell('$ip:5555', 'echo hola')).trim(), 'hola');
    await s.desactivarWifi(serial);
    await Future<void>.delayed(const Duration(seconds: 4));
    expect((await Adb.shell('$ip:5555', 'echo hola')).trim(), '');
    expect((await Adb.shell(serial, 'getprop service.adb.tcp.port')).trim(), isNot('5555'));
    s.dispose();
  }, timeout: const Timeout(Duration(minutes: 2)));
}
