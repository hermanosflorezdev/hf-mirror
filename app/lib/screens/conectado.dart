import 'package:material_ui/material_ui.dart';

import '../services/telefonos.dart';
import '../theme/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/conectar.dart';
import 'grabaciones.dart';
import '../l10n/idioma.dart';

/// Pantalla 3: teléfono conectado.
class PantallaConectado extends StatelessWidget {
  const PantallaConectado(this.servicio, {super.key, required this.alVerGrabaciones});
  final Telefonos servicio;
  final VoidCallback alVerGrabaciones;

  Widget _cabecera(BuildContext context, Telefono t) {
    final datos = [
      if (t.android != null) 'Android ${t.android}',
      if (t.bateria != null) tr('Batería {n}%', {'n': t.bateria}),
      if (t.ancho > 0) '${t.ancho} × ${t.alto}',
      t.latencia == null
          ? (t.wifi ? 'Wi-Fi' : 'USB')
          : '${t.wifi ? 'Wi-Fi' : 'USB'} · ${tr('latencia ~{n} ms', {'n': t.latencia!.round()})}',
      if (t.fps != null) '${t.fps!.round()} fps',
    ];
    final botones = Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        Boton(
          tr('Abrir pantalla'),
          principal: true,
          grande: true,
          icono: const Trazo(Iconos.pantalla, color: C.noche, grosor: 2.2),
          alPulsar: t.conectado || t.abierto ? () => servicio.abrir(t) : null,
        ),
        Boton(
          t.grabando ? tr('Detener grabación') : tr('Grabar pantalla'),
          grabar: true,
          grande: true,
          icono: t.grabando ? Container(width: 12, height: 12, color: C.grabar) : const Punto(C.grabar, tam: 12),
          alPulsar: t.conectado ? () => servicio.grabar(t) : null,
        ),
      ],
    );
    final ficha = Row(
      children: [
        Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: C.mentaFondo, borderRadius: BorderRadius.circular(14)),
          child: Trazo(t.wifi ? Iconos.wifi : Iconos.telefono, tam: 28, color: C.menta),
        ),
        const SizedBox(width: 24),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.titulo, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 20,
                runSpacing: 8,
                children: [for (final d in datos) Text(d, style: const TextStyle(fontSize: 13, color: C.texto2))],
              ),
              if (t.estado == 'unauthorized')
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(tr('Acepta el permiso en su pantalla.'), style: TextStyle(fontSize: 13, color: C.aviso)),
                ),
              if (!t.permiteControl)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    tr(
                      'Para controlar este teléfono activa también «Depuración USB (ajustes de seguridad)» en Opciones de desarrollador.',
                    ),
                    style: TextStyle(fontSize: 12, height: 1.5, color: C.aviso),
                  ),
                ),
              if (t.aviso.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(t.aviso, style: const TextStyle(fontSize: 13, color: C.aviso)),
                ),
              if (t.sesion == 'reconectando' || t.sesion == 'error')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    t.detalle.isEmpty ? tr('Reconectando…') : t.detalle,
                    style: const TextStyle(fontSize: 13, color: C.aviso),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    return Tarjeta(
      child: LayoutBuilder(
        builder: (_, c) => c.maxWidth > 760
            ? Row(
                children: [
                  Expanded(child: ficha),
                  const SizedBox(width: 24),
                  botones,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [ficha, const SizedBox(height: 20), botones],
              ),
      ),
    );
  }

  Widget _opcionCalidad(Calidad c) {
    final elegida = c == servicio.calidad;
    return Expanded(
      child: Material(
        color: elegida ? const Color(0xFF262D39) : Colors.transparent,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => servicio.cambiarCalidad(c),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              children: [
                Text(
                  c.nombre,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: elegida ? C.nube : C.texto2),
                ),
                const SizedBox(height: 2),
                Text(
                  c.detalle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11, color: C.texto2),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _calidad() => Tarjeta(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Calidad de la imagen'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(color: const Color(0xFF11141A), borderRadius: BorderRadius.circular(12)),
          child: Row(children: [for (final c in Calidad.values) _opcionCalidad(c)]),
        ),
        const SizedBox(height: 14),
        Interruptor(tr('Controlar con mouse y teclado'), servicio.controlar, (v) => servicio.opciones(control: v)),
        Interruptor(tr('Mostrar toques al grabar'), servicio.mostrarToques, (v) => servicio.opciones(toques: v)),
        Interruptor(
          tr('Apagar la pantalla del teléfono mientras se ve en el PC'),
          servicio.apagarPantalla,
          (v) => servicio.opciones(apagar: v),
          linea: false,
        ),
      ],
    ),
  );

  Widget _recientes() => Tarjeta(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(tr('Grabaciones recientes'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            TextButton(
              onPressed: alVerGrabaciones,
              child: Text(tr('Ver todas'), style: TextStyle(fontSize: 13, color: C.menta)),
            ),
          ],
        ),
        if (servicio.grabaciones.lista.isEmpty)
          Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(tr('Aún no hay grabaciones'), style: TextStyle(fontSize: 13, color: C.texto2)),
              ),
            ),
          ),
        for (final g in servicio.grabaciones.lista.take(3))
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => servicio.grabaciones.reproducir(g),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(width: 44, height: 56, child: Miniatura(g, chica: true)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.nombre,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 3),
                        Text('${g.duracion} · ${g.detalle}', style: const TextStyle(fontSize: 12, color: C.texto2)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                servicio.visibles.length == 1
                    ? tr('Dispositivo')
                    : tr('Dispositivos ({n})', {'n': servicio.visibles.length}),
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
              ),
            ),
            Boton(tr('Agregar teléfono'), alPulsar: () => agregarTelefono(context, servicio)),
          ],
        ),
        const SizedBox(height: 18),
        for (final t in servicio.visibles) ...[_cabecera(context, t), const SizedBox(height: 16)],
        const SizedBox(height: 4),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _calidad()),
              const SizedBox(width: 20),
              Expanded(child: _recientes()),
            ],
          ),
        ),
      ],
    ),
  );
}
