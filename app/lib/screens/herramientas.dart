import 'package:hf_core/hf_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services/ajustes.dart';
import '../services/telefonos.dart';
import '../theme/tema.dart';
import '../widgets/atajos.dart';
import '../widgets/comunes.dart';
import '../widgets/conectar.dart';
import '../l10n/idioma.dart';

const _g = (Color(0xFF13261E), C.menta), _b = (Color(0xFF16233A), Color(0xFF8DB8FF));
const _y = (Color(0xFF2A2213), C.aviso), _p = (Color(0xFF241C33), Color(0xFFC9A2FF));

/// Pantalla 12: funciones extra.
class PantallaHerramientas extends StatelessWidget {
  const PantallaHerramientas(this.s, {super.key, required this.alVerGrabaciones});
  final Telefonos s;
  final VoidCallback alVerGrabaciones;

  Future<void> _apk(Telefono t) async {
    final f = await HfCore.elegirApk();
    if (f.isNotEmpty) await s.transferencias.enviar(t.serial, f);
  }

  @override
  Widget build(BuildContext context) {
    final t = s.actual, listo = t != null && t.conectado ? t : null;
    VoidCallback? con(void Function(Telefono) f) => listo == null ? null : () => f(listo);
    String k(Accion a) => textoAtajo(s.ajustes.atajos[a.index]);
    void dialogo(Widget w) => showDialog<void>(context: context, builder: (_) => w);
    final tarjetas = [
      _Tarjeta(
        tr('Instalar APK'),
        tr('Arrastra un .apk a la ventana del teléfono y se instala solo. Ideal para probar tus apps.'),
        tr('Elegir APK'),
        '<path d="M12 3v12M7 10l5 5 5-5M4 21h16"/>',
        _g,
        con(_apk),
        extra: _EstadoApk(s),
      ),
      _Tarjeta(
        tr('Captura de pantalla'),
        tr('Guarda una imagen del teléfono en el PC y la deja copiada en el portapapeles.'),
        tr('Capturar'),
        '<path d="M4 8V5a1 1 0 0 1 1-1h3M16 4h3a1 1 0 0 1 1 1v3M20 16v3a1 1 0 0 1-1 1h-3M8 20H5a1 1 0 0 1-1-1v-3"/>',
        _b,
        con(s.capturar),
      ),
      _Tarjeta(
        tr('Escribir desde el PC'),
        tr('Usa el teclado del PC para escribir en cualquier app del teléfono, con tildes y emojis pegados.'),
        tr('Ver atajos'),
        '<path d="M3 6h18v12H3zM7 10h1M11 10h1M15 10h1M7 14h10"/>',
        _p,
        () => avisar(context, tr('Escribir desde el PC'), [
          tr('Haz clic en un campo de texto del teléfono y escribe.'),
          tr('Ctrl + C copia y Ctrl + X corta lo seleccionado en el teléfono. Ctrl + V pega lo que copiaste en el PC.'),
          tr('Los emojis se ponen con Windows + punto.'),
          tr('Clic derecho es Atrás. Ctrl + arrastrar hace zoom.'),
        ]),
      ),
      _Tarjeta(
        tr('Info del teléfono'),
        tr('Batería, temperatura, almacenamiento, versión de Android y apps instaladas.'),
        tr('Ver detalles'),
        '<path d="M12 8h.01M11 12h1v5h1M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18z"/>',
        _b,
        con((t) => dialogo(_Info(s, t))),
      ),
      _Tarjeta(
        tr('Sin cable (Wi-Fi local)'),
        tr('Conecta por la red de tu casa u oficina, sin internet. Se activa una vez con el cable.'),
        s.ajustes.wifi.isEmpty ? tr('Activar') : tr('Administrar'),
        '<path d="M5 12.5a10 10 0 0 1 14 0M8.5 16a5 5 0 0 1 7 0M12 19.5h.01"/>',
        _g,
        listo == null && s.ajustes.wifi.isEmpty ? null : () => dialogo(_Wifi(s)),
      ),
      _Tarjeta(
        tr('Varios teléfonos'),
        tr('Abre una ventana por cada teléfono conectado y graba cada uno por separado.'),
        tr('Ver dispositivos'),
        '<path d="M4 4h8v14H4zM14 7h6v12h-6"/>',
        _y,
        () => dialogo(_Dispositivos(s)),
      ),
      _Tarjeta(
        tr('Cámara como webcam'),
        tr('Usa la cámara del teléfono en Meet, Zoom u OBS. Android 12 o superior.'),
        tr('Configurar'),
        '<path d="M3 7h12v10H3zM15 10l6-3v10l-6-3"/>',
        _p,
        null,
        despues: true,
      ),
      _Tarjeta(
        tr('Notificaciones en el PC'),
        tr('Ver y descartar las notificaciones del teléfono en Windows. Requiere una app pequeña en el teléfono.'),
        tr('Instalar en el teléfono'),
        '<path d="M6 8a6 6 0 0 1 12 0c0 7 3 8 3 8H3s3-1 3-8M10 20a2 2 0 0 0 4 0"/>',
        _y,
        null,
        despues: true,
      ),
      _Tarjeta(
        tr('Atajos de teclado'),
        tr('{grabar} grabar, {captura} captura, {inicio} inicio, {atras} atrás, {completa} pantalla completa.', {
          'grabar': k(Accion.grabar),
          'captura': k(Accion.captura),
          'inicio': k(Accion.inicio),
          'atras': k(Accion.atras),
          'completa': k(Accion.completa),
        }),
        tr('Personalizar'),
        '<path d="M4 7h16M4 12h16M4 17h10"/>',
        _b,
        () => editarAtajos(context, s),
      ),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 28),
      child: LayoutBuilder(
        builder: (_, c) {
          final n = c.maxWidth < 660 ? 2 : 3;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Herramientas'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(
                listo == null
                    ? tr('Conecta un teléfono para usarlas.')
                    : tr('Funciones extra del teléfono, desde el PC.'),
                style: const TextStyle(fontSize: 13, color: C.texto2),
              ),
              SelectorTelefono(s),
              const SizedBox(height: 18),
              for (var i = 0; i < tarjetas.length; i += n) ...[
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var j = i; j < i + n; j++) ...[
                        if (j > i) const SizedBox(width: 16),
                        Expanded(child: j < tarjetas.length ? tarjetas[j] : const SizedBox()),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta(
    this.titulo,
    this.texto,
    this.boton,
    this.icono,
    this.color,
    this.accion, {
    this.despues = false,
    this.extra,
  });
  final String titulo, texto, boton, icono;
  final (Color, Color) color;
  final VoidCallback? accion;
  final bool despues;
  final Widget? extra;

  @override
  Widget build(BuildContext context) => Tarjeta(
    relleno: 18,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color.$1, borderRadius: BorderRadius.circular(10)),
              child: Trazo(icono, tam: 20, color: color.$2),
            ),
            const Spacer(),
            if (despues)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: C.avisoFondo, borderRadius: BorderRadius.circular(6)),
                child: Text(
                  tr('Fase posterior'),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: C.aviso),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        Text(texto, style: const TextStyle(fontSize: 13, height: 1.5, color: C.texto2)),
        ?extra,
        const SizedBox(height: 10),
        const Spacer(),
        Boton(boton, alPulsar: accion),
      ],
    ),
  );
}

class _EstadoApk extends StatelessWidget {
  const _EstadoApk(this.s);
  final Telefonos s;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s.transferencias,
    builder: (_, _) {
      final x = s.transferencias.lista.where((x) => x.apk).firstOrNull;
      if (x == null) return const SizedBox();
      final (texto, color) = switch (x.estado.name) {
        'listo' => (tr('Instalada: {nombre}', {'nombre': x.nombre}), C.menta),
        'error' => (x.motivo, const Color(0xFFFF8A8E)),
        'cancelado' => (tr('Cancelada'), C.texto2),
        _ => (tr('Instalando {nombre}… Si el teléfono pregunta, acepta.', {'nombre': x.nombre}), C.aviso),
      };
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(texto, style: TextStyle(fontSize: 12, color: color)),
      );
    },
  );
}

Widget _ventana(BuildContext context, String titulo, List<Widget> hijos) => AlertDialog(
  backgroundColor: C.grafito,
  title: Text(titulo, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
  content: SizedBox(
    width: 480,
    child: SingleChildScrollView(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos),
    ),
  ),
  actions: [Boton(tr('Cerrar'), principal: true, alPulsar: () => Navigator.pop(context))],
);

class _Info extends StatefulWidget {
  const _Info(this.s, this.t);
  final Telefonos s;
  final Telefono t;
  @override
  State<_Info> createState() => _InfoState();
}

class _InfoState extends State<_Info> {
  late final _datos = widget.s.detalles(widget.t);

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _datos,
    builder: (context, f) => _ventana(context, widget.t.titulo, [
      if (!f.hasData)
        Text(tr('Leyendo…'), style: TextStyle(color: C.texto2))
      else if (f.data!.isEmpty)
        Text(tr('El teléfono no respondió. Inténtalo otra vez.'), style: TextStyle(color: C.aviso)),
      for (final (k, v) in f.data ?? <(String, String)>[])
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 170,
                child: Text(k, style: const TextStyle(fontSize: 14, color: C.texto2)),
              ),
              Expanded(child: SelectableText(v, style: const TextStyle(fontSize: 14))),
            ],
          ),
        ),
    ]),
  );
}

class _Wifi extends StatefulWidget {
  const _Wifi(this.s);
  final Telefonos s;
  @override
  State<_Wifi> createState() => _WifiState();
}

class _WifiState extends State<_Wifi> {
  bool _ocupado = false;
  String _texto = '';
  bool _mal = false;

  Future<void> _activar(Telefono t) async {
    setState(() {
      _ocupado = true;
      _mal = false;
      _texto = tr('Activando… la imagen se corta unos segundos.');
    });
    final e = await widget.s.activarWifi(t);
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _mal = e != null;
      _texto = e ?? tr('Listo. Ya puedes desconectar el cable.');
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.s,
    builder: (context, _) {
      final t = widget.s.actual;
      return _ventana(context, tr('Sin cable (Wi-Fi local)'), [
        Text(
          tr(
            'El PC y el teléfono deben estar en la misma red Wi-Fi. No usa internet. '
            'Si reinicias el teléfono, conecta el cable y actívalo otra vez. Por Wi-Fi la imagen puede ir menos fluida que por cable.',
          ),
          style: const TextStyle(fontSize: 13, height: 1.5, color: C.texto2),
        ),
        const SizedBox(height: 8),
        Text(
          tr(
            'Úsalo en redes de confianza: mientras está activo, el teléfono acepta conexiones de depuración de la red, aunque pide permiso a los equipos nuevos.',
          ),
          style: TextStyle(fontSize: 13, height: 1.5, color: C.aviso),
        ),
        const SizedBox(height: 16),
        for (final e in widget.s.ajustes.wifi.entries)
          _FilaTelefono(
            e.value.nombre,
            widget.s.lista.any((x) => x.hw == e.key && x.wifi && x.conectado)
                ? tr('Conectado · {ip}', {'ip': e.value.ip})
                : tr('Sin conexión · {ip}', {'ip': e.value.ip}),
            [Boton(tr('Desactivar'), alPulsar: _ocupado ? null : () => widget.s.desactivarWifi(e.key))],
          ),
        // Se puede repetir: hace falta después de reiniciar el teléfono.
        if (t != null && t.conectado && !t.wifi && !widget.s.lista.any((x) => x.hw == t.hw && x.wifi && x.conectado))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Boton(
              tr('Activar en {nombre}', {'nombre': t.titulo}),
              principal: true,
              alPulsar: _ocupado ? null : () => _activar(t),
            ),
          ),
        if (_texto.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(_texto, style: TextStyle(fontSize: 13, color: _mal ? C.aviso : C.menta)),
          ),
      ]);
    },
  );
}

class _FilaTelefono extends StatelessWidget {
  const _FilaTelefono(this.nombre, this.estado, this.botones);
  final String nombre, estado;
  final List<Widget> botones;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(nombre, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 3),
              Text(estado, style: const TextStyle(fontSize: 12, color: C.texto2)),
            ],
          ),
        ),
        for (final b in botones) ...[const SizedBox(width: 8), b],
      ],
    ),
  );
}

class _Dispositivos extends StatelessWidget {
  const _Dispositivos(this.s);
  final Telefonos s;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: s,
    builder: (context, _) => _ventana(context, tr('Dispositivos'), [
      if (s.visibles.isEmpty) Text(tr('No hay teléfonos conectados.'), style: TextStyle(fontSize: 14, color: C.texto2)),
      for (final t in s.visibles) ...[
        _FilaTelefono(
          t.titulo,
          [
            t.conectado
                ? (t.wifi ? 'Wi-Fi' : 'USB')
                : t.estado == 'unauthorized'
                ? tr('Esperando permiso')
                : tr('Sin conexión'),
            if (t == s.actual) tr('elegido en la ventana principal'),
            if (t.grabando) tr('grabando'),
          ].join(' · '),
          [
            if (t != s.actual) Boton(tr('Elegir'), alPulsar: () => s.elegir(t)),
            Boton(tr('Abrir'), alPulsar: t.conectado ? () => s.abrir(t) : null),
            Boton(
              t.grabando ? tr('Detener') : tr('Grabar'),
              grabar: true,
              alPulsar: t.conectado ? () => s.grabar(t) : null,
            ),
          ],
        ),
      ],
      const SizedBox(height: 12),
      Boton(tr('Agregar teléfono'), alPulsar: () => agregarTelefono(context, s)),
    ]),
  );
}
