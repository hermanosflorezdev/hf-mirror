import 'package:flutter_test/flutter_test.dart';
import 'package:hf_mirror/services/emparejar.dart';
import 'package:hf_mirror/services/telefonos.dart';
import 'package:hf_mirror/widgets/conectar.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('lista de servicios de la red', () {
    final l = leerMdns('List of discovered mdns services\r\n'
        'adb-ABC123-xYz\t_adb._tcp\t192.168.0.10:5555\r\n'
        'hfmirror-AB\t_adb-tls-pairing._tcp\t192.168.0.10:37111\r\n'
        'adb-ABC123-x\t_adb-tls-connect._tcp.\t192.168.0.10:40000\r\n');
    expect(l.map((x) => x.destino), ['192.168.0.10:5555', '192.168.0.10:37111', '192.168.0.10:40000']);
    expect(l[1].tipo, contains('pairing'));
  });
  test('datos escritos mal', () async {
    final e = Emparejador(() {});
    await e.conCodigo('192.168.0.10', '123456');
    expect(e.paso, PasoQr.error);
    await e.conCodigo('192.168.0.10:37000', '12');
    expect(e.error, contains('6 números'));
    expect(e.textoQr, startsWith('WIFI:T:ADB;S:hfmirror-'));
  });
  testWidgets('código QR', (t) async {
    t.view.physicalSize = const Size(300, 300);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const Center(child: DibujoQr('WIFI:T:ADB;S:hfmirror-PRUEBA22;P:ABCDEFGH2345;;')));
    await expectLater(find.byType(DibujoQr), matchesGoldenFile('imagenes/qr.png'));
  });
  test('la conexión inalámbrica de Android cuenta como Wi-Fi', () {
    expect(Telefono('adb-ABC123-xYz._adb-tls-connect._tcp').wifi, isTrue);
    expect(Telefono('ABCD1234EFGH5678').wifi, isFalse);
  });
}
