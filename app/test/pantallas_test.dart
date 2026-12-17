import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hf_mirror/l10n/idioma.dart';
import 'package:hf_mirror/screens/archivos.dart';
import 'package:hf_mirror/screens/ajustes.dart';
import 'package:hf_mirror/screens/herramientas.dart';
import 'package:hf_mirror/screens/autorizar.dart';
import 'package:hf_mirror/screens/fotos.dart';
import 'package:hf_mirror/screens/conectado.dart';
import 'package:hf_mirror/screens/grabaciones.dart';
import 'package:hf_mirror/screens/inicio.dart';
import 'package:hf_mirror/screens/portapapeles.dart';
import 'package:hf_mirror/services/grabaciones.dart';
import 'package:hf_mirror/services/telefonos.dart';
import 'package:hf_mirror/services/transferencias.dart';
import 'package:hf_mirror/theme/tema.dart';
import 'package:hf_mirror/widgets/marco.dart';
import 'package:material_ui/material_ui.dart';

/// Cada pantalla debe dibujarse sin desbordes en el tamaño mínimo y en el del diseño.
void main() {
  setUpAll(() async {
    for (final (f, a) in [('Inter', 'Inter.ttf'), ('Space Grotesk', 'SpaceGrotesk.ttf')]) {
      final bytes = File('assets/fonts/$a').readAsBytesSync();
      await (FontLoader(f)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });
  // En inglés también: los textos son más largos o más cortos y no deben desbordar.
  for (final idioma in const [Idioma.es, Idioma.en]) {
    for (final tam in const [Size(960, 600), Size(1280, 800)]) {
      for (final nombre in const [
        'herramientas',
        'ajustes',
        'inicio',
        'autorizar',
        'conectado',
        'portapapeles',
        'grabaciones',
        'archivos',
        'fotos',
      ]) {
        testWidgets('$nombre ${tam.width.toInt()} ${idioma.name}', (tester) async {
          ponerIdioma(idioma);
          addTearDown(() => ponerIdioma(Idioma.es));
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            const MethodChannel('hf_core/eventos'),
            (_) async => null,
          );
          tester.view.physicalSize = tam;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final s = Telefonos()
            ..historial.addAll([
              Copia('https://hermanosflorez.com/portafolio', true),
              Copia(
                (idioma == Idioma.en
                        ? 'Hi, I will send you the quote in a moment. '
                        : 'Hola, te envío la cotización en un momento. ') *
                    4,
                false,
              ),
            ]);
          s.grabaciones.carpeta = r'C:\no\existe\Videos\HF Mirror';
          s.grabaciones.lista = [
            for (var i = 1; i < 6; i++)
              Grabacion('C:\\v\\2026-12-0$i 13-20.mp4', DateTime(2026, 12, i), i * 9000000)
                ..ms = i * 31000
                ..ancho = 1080
                ..alto = 2400,
          ];
          if (nombre == 'archivos') {
            s.transferencias.lista.addAll([
              Transferencia('x', r'C:ideo_promocional.mp4', '/sdcard/Download/v.mp4', 100, alTelefono: true)
                ..estado = EstadoT.copiando
                ..hecho = 64
                ..velocidad = 18e6,
              Transferencia('x', '/sdcard/a/IMG_1.jpg', r'C:', 100, alTelefono: false)
                ..estado = EstadoT.error
                ..motivo = tr('El teléfono no permite usar esa carpeta'),
            ]);
          }
          final t = Telefono('x')
            ..nombre = 'POCO X7 Pro'
            ..android = '16'
            ..bateria = '71'
            ..ancho = 1220
            ..alto = 2712
            ..latencia = 31
            ..fps = 60
            ..estado = nombre == 'autorizar' ? 'unauthorized' : 'device';
          if (nombre != 'inicio' && nombre != 'autorizar') {
            s.lista.addAll([
              t,
              Telefono('192.168.0.20:5555')
                ..nombre = 'Redmi Pad Pro'
                ..android = '15'
                ..bateria = '80'
                ..ancho = 1600
                ..alto = 2560
                ..estado = 'device',
            ]);
          }
          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: tema,
              home: Scaffold(
                body: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Menu(elegida: 0, telefono: nombre == 'inicio' ? null : t, alElegir: (_) {}),
                    Expanded(
                      child: switch (nombre) {
                        'inicio' => PantallaInicio(s),
                        'ajustes' => PantallaAjustes(s),
                        'herramientas' => PantallaHerramientas(s, alVerGrabaciones: () {}),
                        'autorizar' => PantallaAutorizar(s, t),
                        'grabaciones' => PantallaGrabaciones(s.grabaciones),
                        'archivos' => PantallaArchivos(s, t),
                        'fotos' => PantallaFotos(s, t),
                        'portapapeles' => PantallaPortapapeles(s),
                        _ => PantallaConectado(s, alVerGrabaciones: () {}),
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byType(Scaffold),
            matchesGoldenFile('imagenes/${nombre}_${tam.width.toInt()}${idioma == Idioma.en ? '_en' : ''}.png'),
          );
          s.dispose();
        });
      }
    }
  }
}
