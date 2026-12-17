import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tema.dart';
import '../l10n/idioma.dart';

/// Ícono de trazo del diseño.
class Trazo extends StatelessWidget {
  const Trazo(this.cuerpo, {super.key, this.tam = 18, this.color = C.texto2, this.grosor = 2, this.caja = 24});
  final String cuerpo;
  final double tam, grosor, caja;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.string(
    '<svg viewBox="0 0 $caja $caja" fill="none" stroke="#000" stroke-width="$grosor">$cuerpo</svg>',
    width: tam,
    height: tam,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

abstract final class Iconos {
  static const telefono = '<rect x="6" y="2" width="12" height="20" rx="2.5"/><path d="M11 18h2"/>';
  static const archivos = '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/>';
  static const fotos =
      '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M3 17l5-4 4 3 3-2 6 5"/>';
  static const portapapeles =
      '<rect x="6" y="4" width="12" height="17" rx="2"/><rect x="9" y="2" width="6" height="4" rx="1"/>';
  static const grabaciones = '<rect x="2" y="5" width="15" height="14" rx="2"/><path d="M17 10l5-3v10l-5-3"/>';
  static const herramientas =
      '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/>'
      '<rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>';
  static const ajustes =
      '<circle cx="12" cy="12" r="3"/><path stroke-linejoin="round" d="M10.2 5.0L10.2 1.7L13.8 1.7L13.8 5.0L15.7 5.8L18.0 3.5L20.5 6.0L18.2 8.3L19.0 10.2L22.3 10.2L22.3 13.8L19.0 13.8L18.2 15.7L20.5 18.0L18.0 20.5L15.7 18.2L13.8 19.0L13.8 22.3L10.2 22.3L10.2 19.0L8.3 18.2L6.0 20.5L3.5 18.0L5.8 15.7L5.0 13.8L1.7 13.8L1.7 10.2L5.0 10.2L5.8 8.3L3.5 6.0L6.0 3.5L8.3 5.8Z"/>';
  static const wifi = '<path d="M5 12.5a10 10 0 0 1 14 0M8.5 16a5 5 0 0 1 7 0M12 19.5h.01"/>';
  static const usb = '<path d="M9 3h6v6H9zM7 9h10v5a5 5 0 0 1-10 0zM12 19v3"/>';
  static const pantalla = '<rect x="3" y="4" width="18" height="13" rx="2"/><path d="M8 21h8M12 17v4"/>';
}

class Punto extends StatelessWidget {
  const Punto(this.color, {super.key, this.tam = 8});
  final Color color;
  final double tam;

  @override
  Widget build(BuildContext context) => Container(
    width: tam,
    height: tam,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class Pastilla extends StatelessWidget {
  const Pastilla(this.texto, {super.key, this.color = C.menta, this.fondo = C.mentaFondo});
  final String texto;
  final Color color, fondo;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Punto(color),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            texto,
            style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );
}

class Boton extends StatelessWidget {
  const Boton(
    this.texto, {
    super.key,
    this.alPulsar,
    this.principal = false,
    this.icono,
    this.grande = false,
    this.grabar = false,
  });
  final String texto;
  final VoidCallback? alPulsar;
  final bool principal, grande, grabar;
  final Widget? icono;

  @override
  Widget build(BuildContext context) {
    final fondo = principal ? C.menta : (grabar ? const Color(0xFF24171A) : Colors.transparent);
    final letra = principal ? C.noche : (grabar ? const Color(0xFFFF8A8E) : C.nube);
    return Opacity(
      opacity: alPulsar == null ? 0.45 : 1,
      child: OutlinedButton(
        onPressed: alPulsar,
        style: OutlinedButton.styleFrom(
          minimumSize: Size(44, grande ? 50 : 44),
          padding: EdgeInsets.symmetric(horizontal: grande ? 22 : 20),
          backgroundColor: fondo,
          foregroundColor: letra,
          disabledForegroundColor: letra,
          side: principal ? BorderSide.none : BorderSide(color: grabar ? const Color(0xFF5A2A2D) : C.borde),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(grande ? 12 : 10)),
          textStyle: TextStyle(
            fontFamily: 'Inter',
            fontSize: grande ? 15 : 14,
            fontWeight: principal || grabar ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icono != null) ...[icono!, const SizedBox(width: 10)],
            Text(texto),
          ],
        ),
      ),
    );
  }
}

class Tarjeta extends StatelessWidget {
  const Tarjeta({super.key, required this.child, this.relleno = 24, this.radio = 16});
  final Widget child;
  final double relleno, radio;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(relleno),
    decoration: BoxDecoration(
      color: C.grafito,
      border: Border.all(color: C.borde),
      borderRadius: BorderRadius.circular(radio),
    ),
    child: child,
  );
}

/// Contenido centrado que se desplaza si la ventana es baja.
class Centrado extends StatelessWidget {
  const Centrado({
    super.key,
    required this.child,
    this.relleno = const EdgeInsets.symmetric(horizontal: 40, vertical: 48),
  });
  final Widget child;
  final EdgeInsets relleno;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, c) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: c.maxHeight, minWidth: c.maxWidth),
        child: Padding(
          padding: relleno,
          child: Center(child: child),
        ),
      ),
    ),
  );
}

void avisar(BuildContext context, String titulo, List<String> lineas) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    backgroundColor: C.grafito,
    title: Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, l) in lineas.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('${i + 1}. $l', style: const TextStyle(fontSize: 14, height: 1.5, color: Color(0xFFC9CED6))),
            ),
        ],
      ),
    ),
    actions: [Boton(tr('Entendido'), principal: true, alPulsar: () => Navigator.pop(ctx))],
  ),
);

class Interruptor extends StatelessWidget {
  const Interruptor(this.texto, this.activo, this.alCambiar, {super.key, this.detalle, this.linea = true});
  final String texto;
  final String? detalle;
  final bool activo, linea;
  final ValueChanged<bool>? alCambiar;

  @override
  Widget build(BuildContext context) => Semantics(
    toggled: activo,
    child: Opacity(
      opacity: alCambiar == null ? 0.45 : 1,
      child: InkWell(
        onTap: alCambiar == null ? null : () => alCambiar!(!activo),
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            border: linea ? const Border(bottom: BorderSide(color: Color(0xFF232833))) : null,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(texto, style: const TextStyle(fontSize: 14)),
                    if (detalle != null) ...[
                      const SizedBox(height: 3),
                      Text(detalle!, style: const TextStyle(fontSize: 12, color: C.texto2)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Container(
                width: 44,
                height: 26,
                padding: const EdgeInsets.all(3),
                alignment: activo ? Alignment.centerRight : Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: activo ? C.menta : const Color(0xFF2E3440),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Punto(activo ? C.noche : C.texto2, tam: 20),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
