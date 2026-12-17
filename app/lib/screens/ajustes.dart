import 'package:hf_core/hf_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services/actualizaciones.dart';
import '../services/ajustes.dart';
import '../services/telefonos.dart';
import '../theme/tema.dart';
import '../widgets/acerca.dart';
import '../widgets/atajos.dart';
import '../widgets/comunes.dart';
import '../l10n/idioma.dart';

/// Pantalla 7: ajustes. Cada cambio se guarda y se aplica al momento.
class PantallaAjustes extends StatelessWidget {
  const PantallaAjustes(this.s, {super.key});
  final Telefonos s;
  Ajustes get a => s.ajustes;

  Widget _fila(String titulo, String detalle, Widget control) => Container(
    constraints: const BoxConstraints(minHeight: 62),
    padding: const EdgeInsets.symmetric(vertical: 8),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0xFF232833))),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: const TextStyle(fontSize: 14)),
              const SizedBox(height: 3),
              Text(
                detalle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: C.texto2),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        control,
      ],
    ),
  );

  Widget _cara(String texto, {bool flecha = true}) => Container(
    height: 36,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: C.panel,
      border: Border.all(color: const Color(0xFF2E3440)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(texto, style: const TextStyle(fontSize: 13)),
        if (flecha) ...[const SizedBox(width: 8), const Trazo('<path d="M6 9l6 6 6-6"/>', tam: 12, grosor: 2.4)],
      ],
    ),
  );

  Widget _lista<T>(
    String titulo,
    String detalle,
    T valor,
    List<T> opciones,
    String Function(T) texto,
    ValueChanged<T> f,
  ) => _fila(
    titulo,
    detalle,
    PopupMenuButton<T>(
      tooltip: '',
      initialValue: valor,
      color: C.grafito,
      onSelected: (v) => v == valor ? null : f(v),
      itemBuilder: (_) => [
        for (final o in opciones)
          PopupMenuItem(
            value: o,
            child: Text(texto(o), style: const TextStyle(fontSize: 14)),
          ),
      ],
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: _cara(texto(valor))),
    ),
  );

  Widget _boton(String titulo, String detalle, String texto, VoidCallback f) => _fila(
    titulo,
    detalle,
    InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: f,
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: _cara(texto, flecha: false)),
    ),
  );

  Widget _si(String titulo, String detalle, bool v, ValueChanged<bool> f) => Container(
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0xFF232833))),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 61),
      child: Align(child: Interruptor(titulo, v, f, detalle: detalle, linea: false)),
    ),
  );

  Widget _seccion(String titulo, List<Widget> filas) => Container(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
    decoration: BoxDecoration(
      color: C.grafito,
      border: Border.all(color: C.borde),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 14, 0, 10),
          child: Text(
            titulo.toUpperCase(),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.8, color: C.menta),
          ),
        ),
        ...filas,
      ],
    ),
  );

  Future<void> _carpeta() async {
    final c = await HfCore.elegirCarpeta();
    if (c.isNotEmpty) await s.cambiarComunes((a) => a.carpeta = c);
  }

  /// Los nombres de los idiomas van en su propio idioma, para encontrarlos aunque no se entienda el actual.
  static String _nombreIdioma(Idioma i) => switch (i) {
    Idioma.auto => '${tr('Automático')} (${idiomaDelSistema() == 'es' ? 'Español' : 'English'})',
    Idioma.es => 'Español',
    Idioma.en => 'English',
  };

  String _corta(String c) =>
      c.split('\\').length <= 2 ? c : c.split('\\').reversed.take(2).toList().reversed.join('\\');

  @override
  Widget build(BuildContext context) {
    final video = _seccion(tr('Video'), [
      _lista(
        tr('Resolución máxima'),
        tr('Menor = más fluido'),
        a.ladoCorto,
        Ajustes.resoluciones,
        (v) => v == 0 ? tr('Nativa') : '${v}p',
        (v) => s.cambiarVideo((a) => a.ladoCorto = v),
      ),
      _lista(
        tr('Cuadros por segundo'),
        tr('Según lo que soporte el teléfono'),
        a.fps,
        Ajustes.cuadros,
        (v) => '$v fps',
        (v) => s.cambiarVideo((a) => a.fps = v),
      ),
      _lista(
        tr('Códec'),
        tr('H.265 pesa menos, H.264 es más compatible'),
        a.h265,
        const [false, true],
        (v) => v ? 'H.265' : 'H.264',
        (v) => s.cambiarVideo((a) => a.h265 = v),
      ),
      _lista(
        tr('Calidad (bitrate)'),
        tr('Más alto = más nítido'),
        a.bitrate,
        Ajustes.bitrates,
        (v) => '${v ~/ 1000000} Mbps',
        (v) => s.cambiarVideo((a) => a.bitrate = v),
      ),
    ]);
    final grabacion = _seccion(tr('Grabación'), [
      _boton(tr('Carpeta de destino'), _corta(s.grabaciones.carpeta), tr('Cambiar'), _carpeta),
      _lista(
        tr('Formato'),
        tr('Se graba sin volver a codificar'),
        a.mkv,
        const [false, true],
        (v) => v ? 'MKV' : 'MP4',
        (v) => s.cambiarComunes((a) => a.mkv = v),
      ),
      _si(tr('Mostrar toques y gestos'), tr('Se ven en el video'), a.toques, (v) => s.opciones(toques: v)),
      _si(tr('Grabar audio del teléfono'), tr('Android 11 o superior'), a.audio, (v) => s.opciones(audio: v)),
    ]);
    final control = _seccion(tr('Control'), [
      _si(
        tr('Controlar con mouse y teclado'),
        tr('Clic = toque, rueda = desplazar'),
        a.controlar,
        (v) => s.opciones(control: v),
      ),
      _si(
        tr('Sincronizar portapapeles'),
        tr('Copiar en el PC y pegar en el teléfono'),
        a.portapapeles,
        (v) => s.opciones(copiar: v),
      ),
      _si(
        tr('Apagar pantalla del teléfono'),
        tr('Ahorra batería mientras se refleja'),
        a.apagar,
        (v) => s.opciones(apagar: v),
      ),
      _si(
        tr('Mantener el teléfono despierto'),
        tr('Evita que se bloquee mientras se refleja'),
        a.despierto,
        (v) => s.cambiarVideo((a) => a.despierto = v),
      ),
    ]);
    final general = _seccion(tr('General'), [
      _lista(tr('Idioma'), enIngles ? 'Idioma' : 'Language', a.idioma, Idioma.values, _nombreIdioma, s.cambiarIdioma),
      _si(
        tr('Abrir ventana al conectar'),
        tr('La pantalla aparece sola'),
        a.abrirAlConectar,
        (v) => s.cambiarComunes((a) => a.abrirAlConectar = v),
      ),
      _si(tr('Ventana siempre encima'), tr('Sobre las demás ventanas'), a.encima, (v) => s.opciones(encima: v)),
      _boton(
        tr('Atajo para grabar'),
        tr('Iniciar o detener'),
        textoAtajo(a.atajos[Accion.grabar.index]),
        () => editarAtajos(context, s),
      ),
      _si(tr('Iniciar con Windows'), tr('Queda en la bandeja del sistema'), a.conWindows, s.cambiarInicio),
    ]);
    final acerca = _seccion(tr('Acerca de'), [
      _boton(
        'HF Mirror $versionApp',
        tr('Hermanos Florez Dev S.A.S. · créditos y licencias'),
        tr('Ver'),
        () => verAcerca(context),
      ),
      _si(
        tr('Avisar si hay una versión nueva'),
        tr('Lo único que usa internet. Se revisa al abrir y cada 24 horas'),
        a.buscarVersion,
        s.cambiarBuscarVersion,
      ),
      _boton(tr('Actualizaciones'), tr('Revisar ahora'), tr('Buscar'), () async {
        final m = ScaffoldMessenger.of(context);
        final bien = await s.actualizaciones.buscar();
        if (bien && s.actualizaciones.nueva != null) return; // el aviso sale solo
        m.showSnackBar(
          SnackBar(content: Text(bien ? tr('Ya tienes la última versión.') : tr('No se pudo revisar. ¿Hay internet?'))),
        );
      }),
    ]);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
      child: LayoutBuilder(
        builder: (_, c) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Ajustes'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            const SizedBox(height: 24),
            if (c.maxWidth < 720)
              for (final x in [video, grabacion, control, general]) ...[x, const SizedBox(height: 20)]
            else
              for (final (x, y) in [(video, grabacion), (control, general)]) ...[
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: x),
                      const SizedBox(width: 20),
                      Expanded(child: y),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
              ],
            acerca,
          ],
        ),
      ),
    );
  }
}
