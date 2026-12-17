import 'package:material_ui/material_ui.dart';

import '../services/telefonos.dart';
import '../theme/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/conectar.dart';
import '../l10n/idioma.dart';

/// Pantalla 1: sin teléfono.
class PantallaInicio extends StatelessWidget {
  const PantallaInicio(this.servicio, {super.key});
  final Telefonos servicio;

  @override
  Widget build(BuildContext context) => Centrado(
    child: Column(
      children: [
        Container(
          width: 96,
          height: 96,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: C.panel,
            border: Border.all(color: C.borde),
            borderRadius: BorderRadius.circular(26),
          ),
          child: const Trazo(
            '<rect x="22" y="6" width="28" height="48" rx="5"/><path d="M33 47h6"/><path d="M36 54v6M30 60h12v6H30z"/>',
            caja: 72,
            tam: 52,
            grosor: 2.5,
            color: C.menta,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          tr('Conecta tu teléfono'),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Space Grotesk',
            fontSize: 32,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.64,
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Text(
            tr(
              'Verás y controlarás la pantalla del teléfono desde el PC, sin internet. Cuando se detecte, la ventana del teléfono se abre sola.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, height: 1.6, color: C.texto2),
          ),
        ),
        const SizedBox(height: 12),
        Pastilla(tr('Buscando dispositivos…')),
        const SizedBox(height: 24),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: FormasDeConectar(servicio)),
        const SizedBox(height: 24),
        Boton(tr('Buscar de nuevo'), principal: true, alPulsar: servicio.buscarDeNuevo),
        const SizedBox(height: 20),
        Text(
          tr('Sin internet · Android 5 o superior · Audio en Android 11+'),
          style: TextStyle(fontSize: 12, color: Color(0xFF8A93A3)),
        ),
      ],
    ),
  );
}
