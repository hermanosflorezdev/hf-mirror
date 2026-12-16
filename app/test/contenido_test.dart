import 'package:flutter_test/flutter_test.dart';
import 'package:hf_mirror/screens/fotos.dart';
import 'package:hf_mirror/services/adb.dart';
import 'package:hf_mirror/services/contenido.dart';
import 'package:hf_mirror/services/transferencias.dart';

void main() {
  test('medios: comas en el nombre, fecha vacía y orden', () {
    final l = leerMedios(
      'Row: 0 _id=1, media_type=3, _size=15, datetaken=1737332148000, date_added=1737332229, duration=56458, _data=/storage/emulated/0/DCIM/a, b=c.mp4\r\n'
      'Row: 1 _id=2, media_type=1, _size=NULL, datetaken=NULL, date_added=1796000000, duration=NULL, _data=/storage/emulated/0/Pictures/Screenshots/x.jpg\n'
      'basura',
    );
    expect(l.map((m) => m.id), [2, 1]);
    expect(l[0].captura, true);
    expect(l[1].ruta, '/storage/emulated/0/DCIM/a, b=c.mp4');
    expect(l[1].duracion, '00:56');
  });
  test('nombres seguros en Windows', () {
    expect(nombreWindows('a:b?.txt'), 'a_b_.txt');
    expect(nombreWindows(r'..\..\x'), r'.._.._x');
    expect(nombreWindows('..'), 'archivo');
    expect(nombreWindows('con.txt'), '_con.txt');
  });
  test('comillas para la consola del teléfono', () => expect(Adb.q("a'b; rm"), r"'a'\''b; rm'"));
  test('tamaños y grupos', () {
    expect(tamano(2500000), '2,4 MB');
    final h = DateTime(2026, 12, 3, 1);
    expect(grupoDe(DateTime(2026, 12, 2, 23), h), 'Ayer');
    expect(grupoDe(DateTime(2026, 10, 2), h), 'Octubre 2026');
  });
}
