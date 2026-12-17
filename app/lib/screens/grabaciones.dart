import 'package:material_ui/material_ui.dart';

import '../services/grabaciones.dart';
import '../theme/tema.dart';
import '../widgets/comunes.dart';
import '../l10n/idioma.dart';

/// Pantalla 6: galería de grabaciones.
class PantallaGrabaciones extends StatefulWidget {
  const PantallaGrabaciones(this.grabaciones, {super.key});
  final Grabaciones grabaciones;

  @override
  State<PantallaGrabaciones> createState() => _PantallaGrabacionesState();
}

class _PantallaGrabacionesState extends State<PantallaGrabaciones> {
  String _buscar = '';

  @override
  void initState() {
    super.initState();
    widget.grabaciones.cargar();
  }

  Widget _cabecera() => Wrap(
    spacing: 16,
    runSpacing: 12,
    crossAxisAlignment: WrapCrossAlignment.center,
    alignment: WrapAlignment.spaceBetween,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Grabaciones'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(
            tr('Se guardan en {carpeta}', {'carpeta': widget.grabaciones.carpeta}),
            style: const TextStyle(fontSize: 13, color: C.texto2),
          ),
        ],
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 220,
            height: 44,
            child: TextField(
              onChanged: (v) => setState(() => _buscar = v.toLowerCase()),
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: tr('Buscar grabación'),
                hintStyle: const TextStyle(fontSize: 14, color: C.texto2),
                filled: true,
                fillColor: C.grafito,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                prefixIcon: const Padding(
                  padding: EdgeInsets.all(13),
                  child: Trazo('<circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/>', tam: 16),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: C.borde),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: C.menta),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Boton(
            tr('Abrir carpeta'),
            icono: const Trazo(Iconos.archivos, tam: 16),
            alPulsar: widget.grabaciones.abrirCarpeta,
          ),
        ],
      ),
    ],
  );

  Widget _tarjeta(Grabacion g) => Semantics(
    button: true,
    label: tr('Reproducir {nombre}', {'nombre': g.nombre}),
    child: Material(
      color: C.grafito,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: C.borde),
      ),
      child: InkWell(
        onTap: () => widget.grabaciones.reproducir(g),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: Miniatura(g)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    g.nombre,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(g.detalle, style: const TextStyle(fontSize: 12, color: C.texto2)),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.grabaciones,
    builder: (_, _) {
      final l = widget.grabaciones.lista.where((g) => g.nombre.toLowerCase().contains(_buscar)).toList();
      return Padding(
        padding: const EdgeInsets.fromLTRB(40, 32, 40, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _cabecera(),
            const SizedBox(height: 24),
            Expanded(
              child: l.isEmpty
                  ? Center(
                      child: Text(
                        _buscar.isEmpty ? tr('Aún no hay grabaciones') : tr('No hay grabaciones con ese nombre'),
                        style: const TextStyle(fontSize: 14, color: C.texto2),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.only(bottom: 32),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 260,
                        mainAxisExtent: 246,
                        mainAxisSpacing: 20,
                        crossAxisSpacing: 20,
                      ),
                      itemCount: l.length,
                      itemBuilder: (_, i) => _tarjeta(l[i]),
                    ),
            ),
          ],
        ),
      );
    },
  );
}

/// Imagen del video con el botón de reproducir y la duración.
class Miniatura extends StatelessWidget {
  const Miniatura(this.g, {super.key, this.chica = false});
  final Grabacion g;
  final bool chica;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: C.panel,
    child: Stack(
      alignment: Alignment.center,
      children: [
        if (g.mini != null)
          Padding(
            padding: EdgeInsets.all(chica ? 3 : 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(chica ? 4 : 12),
              child: RawImage(image: g.mini, fit: BoxFit.contain),
            ),
          ),
        Container(
          width: chica ? 22 : 40,
          height: chica ? 22 : 40,
          decoration: const BoxDecoration(color: Color(0xCC0E1014), shape: BoxShape.circle),
          child: Icon(Icons.play_arrow, size: chica ? 14 : 22, color: C.nube),
        ),
        if (!chica && g.ms > 0)
          Positioned(
            right: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: const Color(0xD90E1014), borderRadius: BorderRadius.circular(5)),
              child: Text(g.duracion, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ),
          ),
      ],
    ),
  );
}
