import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/legacy.dart';

import '../services/telefonos.dart';
import '../theme/tema.dart';
import 'comunes.dart';
import '../l10n/idioma.dart';

const secciones = [
  ('Dispositivo', Iconos.telefono),
  ('Archivos', Iconos.archivos),
  ('Fotos y videos', Iconos.fotos),
  ('Portapapeles', Iconos.portapapeles),
  ('Grabaciones', Iconos.grabaciones),
  ('Herramientas', Iconos.herramientas),
  ('Ajustes', Iconos.ajustes),
];

class BarraTitulo extends StatelessWidget {
  const BarraTitulo({super.key});

  Future<void> _maximizar() async =>
      await windowManager.isMaximized() ? windowManager.unmaximize() : windowManager.maximize();

  @override
  Widget build(BuildContext context) => Container(
    height: 40,
    decoration: const BoxDecoration(
      color: C.barra,
      border: Border(bottom: BorderSide(color: C.linea)),
    ),
    child: Row(
      children: [
        Expanded(
          child: DragToMoveArea(
            child: Row(
              children: [
                const SizedBox(width: 14),
                SvgPicture.asset('assets/hf-mirror-simbolo.svg', width: 20, height: 20),
                const SizedBox(width: 10),
                const Text(
                  'HF Mirror',
                  style: TextStyle(fontFamily: 'Space Grotesk', fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const Expanded(child: SizedBox(height: 39)),
              ],
            ),
          ),
        ),
        _Control(tr('Minimizar'), '<path d="M1 6h10"/>', windowManager.minimize),
        _Control(tr('Maximizar'), '<rect x="1.5" y="1.5" width="9" height="9"/>', _maximizar),
        _Control(tr('Cerrar'), '<path d="M2 2l8 8M10 2l-8 8"/>', windowManager.close, rojo: true),
      ],
    ),
  );
}

class _Control extends StatelessWidget {
  const _Control(this.nombre, this.icono, this.accion, {this.rojo = false});
  final String nombre, icono;
  final VoidCallback accion;
  final bool rojo;

  @override
  Widget build(BuildContext context) => Semantics(
    label: nombre,
    button: true,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: accion,
        hoverColor: rojo ? const Color(0xFFC42B1C) : C.activo,
        child: SizedBox(width: 46, height: 40, child: Center(child: Trazo(icono, caja: 12, tam: 12, grosor: 1))),
      ),
    ),
  );
}

class Menu extends StatelessWidget {
  const Menu({super.key, required this.elegida, required this.alElegir, required this.telefono, this.cuantos = 1});
  final int cuantos;
  final int elegida;
  final ValueChanged<int> alElegir;
  final Telefono? telefono;

  (String, Color) get _estado {
    final t = telefono;
    if (cuantos > 1) return (tr('{n} teléfonos conectados', {'n': cuantos}), C.menta);
    if (t == null) return (tr('Sin dispositivo'), C.texto2);
    if (t.conectado) return (t.wifi ? tr('Conectado por Wi-Fi') : tr('Conectado por USB'), C.menta);
    if (t.estado == 'unauthorized') return (tr('Esperando permiso'), C.aviso);
    return (tr('Sin conexión'), C.texto2);
  }

  Widget _opcion(int i) {
    final color = i == elegida ? C.nube : C.texto2;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: i == elegida ? C.activo : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => alElegir(i),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                Trazo(secciones[i].$2, color: color),
                const SizedBox(width: 12),
                Text(
                  tr(secciones[i].$1),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (texto, color) = _estado;
    return Container(
      width: 240,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      decoration: const BoxDecoration(
        color: C.panel,
        border: Border(right: BorderSide(color: C.linea)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: ListView(children: [for (var i = 0; i < secciones.length; i++) _opcion(i)])),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: C.grafito, borderRadius: BorderRadius.circular(10)),
            child: Row(
              children: [
                Punto(color),
                const SizedBox(width: 10),
                Text(texto, style: TextStyle(fontSize: 13, color: color)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
