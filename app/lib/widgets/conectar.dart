import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../services/emparejar.dart';
import '../services/telefonos.dart';
import '../theme/tema.dart';
import 'comunes.dart';
import '../l10n/idioma.dart';

/// Botones en fila para elegir una opción.
class Selector<T> extends StatelessWidget {
  const Selector(this.opciones, this.elegida, this.alElegir, {super.key});
  final List<(T, String, String)> opciones; // valor, texto, ícono
  final T? elegida;
  final ValueChanged<T> alElegir;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(12)),
    child: Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final (v, texto, icono) in opciones)
          Semantics(
            selected: v == elegida,
            child: Material(
              color: v == elegida ? const Color(0xFF262D39) : Colors.transparent,
              borderRadius: BorderRadius.circular(9),
              child: InkWell(
                borderRadius: BorderRadius.circular(9),
                onTap: () => alElegir(v),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Trazo(icono, tam: 16, color: v == elegida ? C.menta : C.texto2),
                      const SizedBox(width: 10),
                      Text(
                        texto,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: v == elegida ? C.nube : C.texto2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Para elegir el teléfono. Solo se ve si hay más de uno.
class SelectorTelefono extends StatelessWidget {
  const SelectorTelefono(this.s, {super.key});
  final Telefonos s;

  @override
  Widget build(BuildContext context) {
    final l = s.conectados;
    if (l.length < 2) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Selector<Telefono>(
          [for (final t in l) (t, t.titulo, t.wifi ? Iconos.wifi : Iconos.telefono)],
          s.actual,
          s.elegir,
        ),
      ),
    );
  }
}

/// Dibujo de un código QR, hecho en el PC.
class DibujoQr extends StatelessWidget {
  const DibujoQr(this.texto, {super.key, this.lado = 200});
  final String texto;
  final double lado;

  @override
  Widget build(BuildContext context) => Container(
    width: lado,
    height: lado,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
    child: CustomPaint(painter: _PintorQr(texto)),
  );
}

class _PintorQr extends CustomPainter {
  _PintorQr(this.texto) : _qr = QrImage(QrCode(payload: QrPayload.fromString(texto)));
  final String texto;
  final QrImage _qr;

  @override
  void paint(Canvas canvas, Size size) {
    final n = _qr.moduleCount, u = size.width / n;
    final p = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var f = 0; f < n; f++) {
      for (var c = 0; c < n; c++) {
        if (_qr.isDark(f, c)) canvas.drawRect(Rect.fromLTRB(c * u, f * u, (c + 1) * u, (f + 1) * u), p);
      }
    }
  }

  @override
  bool shouldRepaint(_PintorQr o) => o.texto != texto;
}

List<(String, String)> get _pasosUsb => [
  (tr('Activa Opciones de desarrollador'), tr('Ajustes › Acerca del teléfono › toca 7 veces «Número de compilación».')),
  (tr('Activa Depuración USB'), tr('Ajustes › Sistema › Opciones de desarrollador › Depuración USB.')),
  (tr('Conecta el cable'), tr('Usa un cable de datos (no solo de carga) y acepta el permiso en el teléfono.')),
];
List<(String, String)> get _pasosWifi => [
  (tr('Usa la misma red Wi-Fi'), tr('El PC y el teléfono deben estar en la misma red. No hace falta internet.')),
  (
    tr('Activa Depuración inalámbrica'),
    tr(
      'Ajustes › Opciones de desarrollador › Depuración inalámbrica. Si no ves esas opciones, toca 7 veces el número de compilación en «Acerca del teléfono».',
    ),
  ),
  (tr('Escanea este código'), tr('Dentro de Depuración inalámbrica, toca «Vincular dispositivo con código QR».')),
];

Widget _paso(int i, (String, String) p) => Tarjeta(
  relleno: 18,
  radio: 14,
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: C.borde, borderRadius: BorderRadius.circular(8)),
        child: Text(
          '${i + 1}',
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: C.menta),
        ),
      ),
      const SizedBox(width: 14),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.$1, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(p.$2, style: const TextStyle(fontSize: 13, height: 1.5, color: C.texto2)),
          ],
        ),
      ),
    ],
  ),
);

/// Cómo conectar un teléfono: con cable o por Wi-Fi.
class FormasDeConectar extends StatefulWidget {
  const FormasDeConectar(this.s, {super.key, this.wifi = false, this.alListo});
  final Telefonos s;
  final bool wifi;
  final VoidCallback? alListo;
  @override
  State<FormasDeConectar> createState() => _FormasDeConectarState();
}

class _FormasDeConectarState extends State<FormasDeConectar> {
  late bool _wifi = widget.wifi;
  Emparejador? _e;
  bool _manual = false;
  final _destino = TextEditingController(), _codigo = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (_wifi) _nuevo();
  }

  void _nuevo() {
    _e?.cerrar();
    _e = Emparejador(() {
      if (!mounted) return;
      setState(() {});
      if (_e?.paso == PasoQr.listo) widget.alListo?.call();
    })..empezar();
  }

  @override
  void dispose() {
    _e?.cerrar();
    _destino.dispose();
    _codigo.dispose();
    super.dispose();
  }

  void _elegir(bool w) => setState(() {
    _wifi = w;
    _e?.cerrar();
    _e = null;
    if (w) _nuevo();
  });

  (String, Color) get _estado => switch (_e!.paso) {
    PasoQr.esperando => (tr('Esperando que escanees el código…'), C.menta),
    PasoQr.vinculando => (tr('Vinculando…'), C.aviso),
    PasoQr.conectando => (tr('Conectando…'), C.aviso),
    PasoQr.listo => (tr('¡Conectado!'), C.menta),
    PasoQr.error => (_e!.error, C.aviso),
  };

  Widget _campo(TextEditingController c, String pista, double ancho) => SizedBox(
    width: ancho,
    height: 44,
    child: TextField(
      controller: c,
      style: const TextStyle(fontSize: 14),
      decoration: InputDecoration(
        hintText: pista,
        hintStyle: const TextStyle(fontSize: 14, color: C.texto2),
        filled: true,
        fillColor: C.panel,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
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
  );

  Widget _porWifi() {
    final (texto, color) = _estado;
    final ocupado = _e!.paso == PasoQr.vinculando || _e!.paso == PasoQr.conectando;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [
                  for (final (i, p) in _pasosWifi.indexed) ...[if (i > 0) const SizedBox(height: 12), _paso(i, p)],
                ],
              ),
            ),
            const SizedBox(width: 24),
            Column(
              children: [
                DibujoQr(_e!.textoQr),
                const SizedBox(height: 14),
                SizedBox(
                  width: 200,
                  child: Text(
                    texto,
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, height: 1.4, color: color),
                  ),
                ),
                if (_e!.paso == PasoQr.error) ...[
                  const SizedBox(height: 10),
                  Boton(tr('Intentar de nuevo'), alPulsar: () => setState(_nuevo)),
                ],
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (!_manual)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => setState(() => _manual = true),
              child: Text(tr('¿No puedes escanear? Usa un código de 6 números'), style: TextStyle(color: C.menta)),
            ),
          )
        else
          Tarjeta(
            relleno: 18,
            radio: 14,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr(
                    'En Depuración inalámbrica toca «Vincular dispositivo con código de sincronización» y copia aquí los dos datos que salen.',
                  ),
                  style: TextStyle(fontSize: 13, height: 1.5, color: C.texto2),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _campo(_destino, tr('Dirección IP y puerto'), 220),
                    _campo(_codigo, tr('Código'), 120),
                    Boton(
                      tr('Vincular'),
                      principal: true,
                      alPulsar: ocupado ? null : () => _e!.conCodigo(_destino.text, _codigo.text),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Text(
          tr(
            'Android 11 o superior. En uno más antiguo, conecta el cable una vez y usa Herramientas › Sin cable. '
            'Si Windows pregunta, permite a adb usar redes privadas.',
          ),
          style: const TextStyle(fontSize: 12, height: 1.5, color: C.texto2),
        ),
        for (final w in widget.s.ajustes.wifi.values)
          if (!widget.s.conectados.any((t) => t.serial == '${w.ip}:5555'))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                tr('Buscando {nombre} en {ip}… Se conecta solo si está en la red.', {'nombre': w.nombre, 'ip': w.ip}),
                style: const TextStyle(fontSize: 13, color: C.texto2),
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Selector<bool>([(false, tr('Con cable USB'), Iconos.usb), (true, tr('Por Wi-Fi'), Iconos.wifi)], _wifi, _elegir),
      const SizedBox(height: 20),
      if (_wifi)
        _porWifi()
      else
        for (final (i, p) in _pasosUsb.indexed) ...[if (i > 0) const SizedBox(height: 12), _paso(i, p)],
    ],
  );
}

Future<void> agregarTelefono(BuildContext context, Telefonos s) => showDialog<void>(
  context: context,
  builder: (ctx) => AlertDialog(
    backgroundColor: C.noche,
    title: Text(tr('Agregar teléfono'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
    content: SizedBox(width: 700, child: SingleChildScrollView(child: FormasDeConectar(s, wifi: true))),
    actions: [Boton(tr('Cerrar'), principal: true, alPulsar: () => Navigator.pop(ctx))],
  ),
);
