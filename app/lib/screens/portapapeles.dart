import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/telefonos.dart';
import '../theme/tema.dart';
import '../widgets/comunes.dart';
import '../l10n/idioma.dart';

/// Pantalla 11: portapapeles (en v1, solo texto y enlaces).
class PantallaPortapapeles extends StatelessWidget {
  const PantallaPortapapeles(this.servicio, {super.key});
  final Telefonos servicio;

  static String _hace(DateTime h) {
    final d = DateTime.now().difference(h);
    if (d.inMinutes < 1) return tr('Hace un momento');
    if (d.inHours < 1) return tr('Hace {n} min', {'n': d.inMinutes});
    return tr('Hace {n} h', {'n': d.inHours});
  }

  Widget _opciones() => Tarjeta(
    relleno: 20,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Interruptor(
          tr('Sincronización automática'),
          servicio.portapapeles,
          (v) => servicio.opciones(copiar: v),
          detalle: servicio.portapapeles ? tr('Activa · PC y todos los teléfonos') : tr('Apagada'),
        ),
        Interruptor(
          tr('Guardar historial'),
          servicio.guardarHistorial,
          servicio.cambiarHistorial,
          detalle: tr('Últimos 50 elementos, hasta cerrar la app'),
          linea: false,
        ),
        const SizedBox(height: 12),
        for (final t in servicio.conectados)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Punto(t.sesion == 'conectado' && servicio.portapapeles ? C.menta : C.texto2),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(t.titulo, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                ),
                if (t.sesion == 'conectado')
                  Text(
                    servicio.portapapeles ? tr('Compartiendo') : tr('Apagado'),
                    style: const TextStyle(fontSize: 12, color: C.texto2),
                  )
                else
                  TextButton(
                    onPressed: t.conectado ? () => servicio.abrir(t) : null,
                    child: Text(tr('Abrir ventana'), style: TextStyle(fontSize: 12, color: C.menta)),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 4),
        Text(
          tr(
            'Se copian textos y enlaces. Cada teléfono participa mientras su ventana está abierta. '
            'Las contraseñas copiadas desde un gestor no se envían solas.',
          ),
          style: const TextStyle(fontSize: 12, height: 1.5, color: C.texto2),
        ),
      ],
    ),
  );

  Widget _copia(Copia c) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(12)),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: const Color(0xFF232833), borderRadius: BorderRadius.circular(8)),
          child: const Text(
            'Aa',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: C.texto2),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                c.texto.substring(0, c.texto.length.clamp(0, 300)).replaceAll(RegExp(r'\s+'), ' '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 4),
              Text(
                '${_hace(c.hora)} · ${c.enlace ? tr('enlace') : tr('texto')}',
                style: const TextStyle(fontSize: 12, color: C.texto2),
              ),
            ],
          ),
        ),
        const SizedBox(width: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: c.delPc ? C.mentaFondo : const Color(0xFF16233A),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            c.delPc
                ? tr('PC → todos')
                : tr('{origen} → todos', {'origen': c.origen.isEmpty ? tr('Teléfono') : c.origen}),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: c.delPc ? C.menta : const Color(0xFF8DB8FF),
            ),
          ),
        ),
        IconButton(
          tooltip: tr('Copiar de nuevo'),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          onPressed: () => Clipboard.setData(ClipboardData(text: c.texto)),
          icon: const Trazo(
            '<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V6a2 2 0 0 0-2-2H6a2 2 0 0 0-2 2v8a2 2 0 0 0 2 2h2"/>',
            tam: 16,
          ),
        ),
      ],
    ),
  );

  Widget _historial() => Tarjeta(
    relleno: 20,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(tr('Historial'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            TextButton(
              onPressed: servicio.historial.isEmpty ? null : servicio.borrarHistorial,
              child: Text(tr('Borrar historial'), style: TextStyle(fontSize: 13, color: C.texto2)),
            ),
          ],
        ),
        if (servicio.historial.isEmpty)
          Padding(
            padding: EdgeInsets.all(32),
            child: Text(
              tr('Aún no hay nada copiado'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: C.texto2),
            ),
          ),
        for (final c in servicio.historial) _copia(c),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Portapapeles'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(
          tr('Lo que copias en el PC o en un teléfono se puede pegar en todos los demás.'),
          style: TextStyle(fontSize: 13, color: C.texto2),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (_, c) => c.maxWidth < 780
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_opciones(), const SizedBox(height: 20), _historial()],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 320, child: _opciones()),
                    const SizedBox(width: 20),
                    Expanded(child: _historial()),
                  ],
                ),
        ),
      ],
    ),
  );
}
