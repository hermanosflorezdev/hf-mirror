import 'package:material_ui/material_ui.dart';

import '../services/telefonos.dart';
import '../theme/tema.dart';
import '../widgets/comunes.dart';
import '../l10n/idioma.dart';

/// Pantalla 2: teléfono detectado, esperando permiso.
class PantallaAutorizar extends StatelessWidget {
  const PantallaAutorizar(this.servicio, this.t, {super.key});
  final Telefonos servicio;
  final Telefono t;

  static List<String> get _pasos => [
    tr('Desbloquea el teléfono.'),
    tr('Marca «Permitir siempre desde este equipo».'),
    tr('Toca «Permitir».'),
  ];
  static List<String> get _ayuda => [
    tr('Desbloquea el teléfono y deja la pantalla encendida.'),
    tr('Desconecta el cable y vuelve a conectarlo.'),
    tr('En Opciones de desarrollador, toca «Revocar autorizaciones de depuración USB» y conecta otra vez.'),
    tr('Prueba otro cable u otro puerto USB.'),
  ];

  Widget _dibujo() => Container(
    width: 260,
    height: 520,
    padding: const EdgeInsets.all(20),
    alignment: Alignment.bottomCenter,
    decoration: BoxDecoration(
      color: C.panel,
      border: Border.all(color: C.borde, width: 8),
      borderRadius: BorderRadius.circular(36),
    ),
    child: Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: const Color(0xFF232833), borderRadius: BorderRadius.circular(18)),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('¿Permitir depuración USB?'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Text(
            tr('Huella digital de la clave RSA del equipo'),
            style: TextStyle(fontSize: 12, height: 1.5, color: C.texto2),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 16,
                height: 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: C.menta, borderRadius: BorderRadius.circular(4)),
                child: const Trazo('<path d="M2 6l3 3 5-6"/>', caja: 12, tam: 10, grosor: 2.4, color: C.noche),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(tr('Permitir siempre desde este equipo'), style: TextStyle(fontSize: 12))),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  tr('Cancelar'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.texto2),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  border: Border.all(color: C.menta, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tr('Permitir'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.menta),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Centrado(
    relleno: const EdgeInsets.symmetric(horizontal: 48, vertical: 40),
    child: Wrap(
      spacing: 64,
      runSpacing: 32,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _dibujo(),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Pastilla(tr('Teléfono detectado: {nombre}', {'nombre': t.titulo}), color: C.aviso, fondo: C.avisoFondo),
              const SizedBox(height: 20),
              Text(
                tr('Acepta el permiso en tu teléfono'),
                style: TextStyle(
                  fontFamily: 'Space Grotesk',
                  fontSize: 30,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.6,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                tr('Por seguridad, Android pide confirmar la conexión la primera vez. Solo se hace una vez por PC.'),
                style: TextStyle(fontSize: 15, height: 1.6, color: C.texto2),
              ),
              const SizedBox(height: 20),
              for (final (i, p) in _pasos.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    '${i + 1}.  $p',
                    style: const TextStyle(fontSize: 14, height: 1.5, color: Color(0xFFC9CED6)),
                  ),
                ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  Boton(tr('Ya lo acepté'), principal: true, alPulsar: servicio.buscarDeNuevo),
                  Boton(
                    tr('No me aparece el aviso'),
                    alPulsar: () => avisar(context, tr('Si no aparece el aviso'), _ayuda),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
