import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:hf_core/hf_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services/actualizaciones.dart';
import '../services/telefonos.dart';
import '../theme/tema.dart';
import 'comunes.dart';
import '../l10n/idioma.dart';

/// Programas de otros que vienen dentro de la app.
const creditos = [
  (
    'scrcpy (servidor) 5.0.1',
    'Romain Vimont y Genymobile · Apache 2.0',
    'assets/licencias/scrcpy.txt',
    'github.com/Genymobile/scrcpy',
  ),
  (
    'FFmpeg 8.1.4',
    'Proyecto FFmpeg · LGPL 3 · enlazado dinámico, sin cambios: puedes reemplazar sus DLL',
    'assets/licencias/ffmpeg.txt',
    'ffmpeg.org · compilado por github.com/BtbN/FFmpeg-Builds',
  ),
  (
    'ADB (platform-tools) 37.0.3',
    'The Android Open Source Project · Apache 2.0',
    'assets/licencias/adb.txt',
    'android.googlesource.com',
  ),
  ('Inter', 'The Inter Project Authors · SIL OFL 1.1', 'assets/fonts/Inter-OFL.txt', 'rsms.me/inter'),
  (
    'Space Grotesk',
    'Florian Karsten · SIL OFL 1.1',
    'assets/fonts/SpaceGrotesk-OFL.txt',
    'github.com/floriankarsten/space-grotesk',
  ),
];

Future<void> verAcerca(BuildContext context) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    backgroundColor: C.grafito,
    title: Row(
      children: [
        SvgPicture.asset('assets/hf-mirror-simbolo.svg', width: 34, height: 34),
        const SizedBox(width: 14),
        const Text(
          'HF Mirror $versionApp',
          style: TextStyle(fontFamily: 'Space Grotesk', fontSize: 22, fontWeight: FontWeight.w700),
        ),
      ],
    ),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr(
                'Hecho por Hermanos Florez Dev S.A.S.\nTodo funciona en tu PC. La app no envía tus datos a ningún lado.',
              ),
              style: TextStyle(fontSize: 14, height: 1.5, color: C.texto2),
            ),
            const SizedBox(height: 18),
            Text(tr('Usa estos programas libres'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            for (final (nombre, quien, ruta, sitio) in creditos)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(tr(nombre), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                          const SizedBox(height: 2),
                          Text(
                            '${tr(quien)}\n${tr(sitio)}',
                            style: const TextStyle(fontSize: 12, height: 1.4, color: C.texto2),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () => _verTexto(ctx, nombre, ruta),
                      child: Text(tr('Licencia'), style: TextStyle(color: C.menta)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      Boton(
        tr('Otras licencias'),
        alPulsar: () => showLicensePage(context: ctx, applicationName: 'HF Mirror', applicationVersion: versionApp),
      ),
      Boton(tr('Cerrar'), principal: true, alPulsar: () => Navigator.pop(ctx)),
    ],
  ),
);

void _verTexto(BuildContext context, String titulo, String ruta) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    backgroundColor: C.grafito,
    title: Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
    content: SizedBox(
      width: 640,
      height: 420,
      child: FutureBuilder(
        future: rootBundle.loadString(ruta),
        builder: (_, f) {
          // En una lista por partes: hay textos muy largos.
          final l = (f.data ?? '').split('\n');
          return ListView.builder(
            itemCount: l.length,
            itemBuilder: (_, i) =>
                Text(l[i].trimRight(), style: const TextStyle(fontSize: 12, height: 1.4, color: Color(0xFFC9CED6))),
          );
        },
      ),
    ),
    actions: [Boton(tr('Cerrar'), principal: true, alPulsar: () => Navigator.pop(ctx))],
  ),
);

/// Aviso de versión nueva.
class AvisoActualizacion extends StatelessWidget {
  const AvisoActualizacion(this.s, {super.key});
  final Telefonos s;
  Actualizaciones get a => s.actualizaciones;

  bool get _ocupado => s.lista.any((t) => t.grabando) || s.transferencias.hayActivas;

  Future<void> _actualizar() async {
    if (a.estado != EstadoAct.lista && !await a.descargar()) return;
    if (_ocupado) return; // terminó de bajar, pero empezó una grabación
    await a.instalar();
    await HfCore.salir();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([a, s, s.transferencias]),
    builder: (context, _) {
      final n = a.nueva;
      if (n == null) return const SizedBox();
      final bajando = a.estado == EstadoAct.descargando;
      return PopScope(
        canPop: !bajando && !n.obligatoria,
        child: AlertDialog(
          backgroundColor: C.grafito,
          title: Text(
            tr('Hay una versión nueva: {version}', {'version': n.version}),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: SingleChildScrollView(
                    child: Text(n.notas, style: const TextStyle(fontSize: 14, height: 1.5, color: Color(0xFFC9CED6))),
                  ),
                ),
                if (n.obligatoria)
                  Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(tr('Esta actualización es necesaria.'), style: TextStyle(fontSize: 13, color: C.aviso)),
                  ),
                if (bajando) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    value: a.avance > 0 ? a.avance : null,
                    color: C.menta,
                    backgroundColor: C.borde,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('Descargando {n} %', {'n': (a.avance * 100).round()}),
                    style: const TextStyle(fontSize: 13, color: C.texto2),
                  ),
                ],
                if (a.estado == EstadoAct.error)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(a.error, style: const TextStyle(fontSize: 13, color: C.aviso)),
                  ),
                if (_ocupado)
                  Padding(
                    padding: EdgeInsets.only(top: 12),
                    child: Text(
                      tr('Espera a que terminen las grabaciones y las copias.'),
                      style: TextStyle(fontSize: 13, color: C.aviso),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            if (!n.obligatoria) Boton(tr('Más tarde'), alPulsar: bajando ? null : () => Navigator.pop(context)),
            Boton(tr('Actualizar'), principal: true, alPulsar: bajando || _ocupado ? null : _actualizar),
          ],
        ),
      );
    },
  );
}
