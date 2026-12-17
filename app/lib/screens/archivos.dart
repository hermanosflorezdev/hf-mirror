import 'dart:async';

import 'package:hf_core/hf_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services/contenido.dart';
import '../services/telefonos.dart';
import '../services/transferencias.dart';
import '../theme/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/conectar.dart';
import '../l10n/idioma.dart';

const _accesos = [
  ('Descargas', '/sdcard/Download'),
  ('Cámara', '/sdcard/DCIM/Camera'),
  ('Documentos', '/sdcard/Documents'),
  ('Música', '/sdcard/Music'),
  ('Todo', '/sdcard'),
];

/// Lo que se arrastra de un lado al otro.
class _Carga {
  _Carga(this.delPc, this.entradas);
  final bool delPc;
  final List<Entrada> entradas;
}

/// Pantalla 9: explorador doble y cola de transferencias.
class PantallaArchivos extends StatefulWidget {
  const PantallaArchivos(this.servicio, this.t, {super.key});
  final Telefonos servicio;
  final Telefono? t;

  @override
  State<PantallaArchivos> createState() => _PantallaArchivosState();
}

class _PantallaArchivosState extends State<PantallaArchivos> {
  List<Entrada>? _pc, _tel;
  bool _cargaPc = true, _cargaTel = true;
  final _selPc = <String>{}, _selTel = <String>{};
  (int, int)? _espacio;
  String? _serial;
  late final StreamSubscription<Transferencia> _oir;
  Timer? _refrescar;

  Telefonos get s => widget.servicio;
  String get _carpetaTel => s.carpetasTel[_serial] ?? '/sdcard/Download';
  Telefono? get t => widget.t != null && widget.t!.conectado ? widget.t : null;

  @override
  void initState() {
    super.initState();
    _oir = s.transferencias.alTerminar.stream.listen((_) {
      _refrescar?.cancel();
      _refrescar = Timer(const Duration(milliseconds: 600), () {
        _abrirPc(s.carpetaPc, limpiar: false);
        _abrirTel(_carpetaTel, limpiar: false);
      });
    });
    _inicio();
  }

  Future<void> _inicio() async {
    if (s.carpetaPc.isEmpty) {
      try {
        s.carpetaPc = await HfCore.carpetaDescargas();
      } catch (_) {}
    }
    await _abrirPc(s.carpetaPc);
    _telefono();
  }

  void _telefono() {
    if (t?.serial == _serial) return;
    _serial = t?.serial;
    _tel = null;
    _espacio = null;
    _selTel.clear();
    if (_serial != null) _abrirTel(_carpetaTel);
  }

  @override
  void didUpdateWidget(PantallaArchivos v) {
    super.didUpdateWidget(v);
    _telefono();
  }

  @override
  void dispose() {
    _oir.cancel();
    _refrescar?.cancel();
    super.dispose();
  }

  Future<void> _abrirPc(String dir, {bool limpiar = true}) async {
    s.carpetaPc = dir;
    if (limpiar) setState(() => _cargaPc = true);
    final l = await listarPc(dir);
    if (!mounted || s.carpetaPc != dir) return;
    setState(() {
      _pc = l;
      _cargaPc = false;
      limpiar ? _selPc.clear() : _selPc.retainAll((l ?? []).map((e) => e.ruta).toSet());
    });
  }

  Future<void> _abrirTel(String dir, {bool limpiar = true}) async {
    final serial = _serial;
    if (serial == null) return;
    s.carpetasTel[serial] = dir;
    if (limpiar) setState(() => _cargaTel = true);
    final l = await listarTelefono(serial, dir);
    if (!mounted || _carpetaTel != dir || serial != _serial) return;
    setState(() {
      _tel = l;
      _cargaTel = false;
      limpiar ? _selTel.clear() : _selTel.retainAll((l ?? []).map((e) => e.ruta).toSet());
    });
    final e = await espacio(serial);
    if (mounted && e != null && serial == _serial) setState(() => _espacio = e);
  }

  void _enviar(Iterable<Entrada> l) {
    if (t == null || l.isEmpty) return;
    s.transferencias.enviar(t!.serial, [for (final e in l) e.ruta], carpeta: _carpetaTel);
    setState(_selPc.clear);
  }

  void _traer(Iterable<Entrada> l) {
    if (t == null || l.isEmpty || s.carpetaPc.isEmpty) return;
    s.transferencias.traer(t!.serial, [
      for (final e in l)
        if (!e.esCarpeta) (ruta: e.ruta, bytes: e.bytes),
    ], s.carpetaPc);
    for (final e in l.where((e) => e.esCarpeta)) {
      s.transferencias.traerCarpeta(t!.serial, e.ruta, s.carpetaPc);
    }
    setState(_selTel.clear);
  }

  Widget _cabecera() {
    final e = _espacio;
    String gb(int b) => '${(b / 1e9).round()} GB';
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('Archivos'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text(
                tr('Arrastra de un lado al otro o usa las flechas. Todo es local, sin internet.'),
                style: TextStyle(fontSize: 13, color: C.texto2),
              ),
            ],
          ),
        ),
        if (e != null && t != null) ...[
          const SizedBox(width: 16),
          Text(
            '${t!.titulo}: ${tr('{libre} libres de {total}', {'libre': gb(e.$1), 'total': gb(e.$2)})}',
            style: const TextStyle(fontSize: 12, color: C.texto2),
          ),
          const SizedBox(width: 10),
          SizedBox(width: 120, child: Barra(e.$2 == 0 ? 0 : 1 - e.$1 / e.$2, C.menta)),
        ],
      ],
    );
  }

  Widget _panel({
    required bool pc,
    required String titulo,
    required String ruta,
    required List<Entrada>? lista,
    required bool cargando,
    required Set<String> sel,
    required void Function(String) abrir,
    required VoidCallback? subir,
    Widget? extra,
  }) {
    final arrastre = sel.isEmpty ? <Entrada>[] : (lista ?? []).where((e) => sel.contains(e.ruta)).toList();
    return Expanded(
      child: DragTarget<_Carga>(
        onWillAcceptWithDetails: (d) => d.data.delPc != pc && t != null,
        onAcceptWithDetails: (d) => pc ? _traer(d.data.entradas) : _enviar(d.data.entradas),
        builder: (_, encima, _) => Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: C.grafito,
            border: Border.all(color: encima.isEmpty ? C.borde : C.menta),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Material(
            color: Colors.transparent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 5, 6, 5),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: C.borde)),
                  ),
                  child: Row(
                    children: [
                      Trazo(pc ? Iconos.pantalla : Iconos.telefono, tam: 16, color: C.menta),
                      const SizedBox(width: 10),
                      Text(titulo, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          ruta,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: C.texto2),
                        ),
                      ),
                      IconButton(
                        tooltip: tr('Subir una carpeta'),
                        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                        onPressed: subir,
                        icon: Opacity(
                          opacity: subir == null ? 0.35 : 1,
                          child: const Trazo('<path d="M12 19V5M6 11l6-6 6 6"/>', tam: 16),
                        ),
                      ),
                    ],
                  ),
                ),
                ?extra,
                Expanded(
                  child: !pc && t == null
                      ? _Aviso(tr('Conecta el teléfono para ver sus archivos'))
                      : cargando
                      ? const Center(
                          child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)),
                        )
                      : lista == null
                      ? _Aviso(tr('No se puede abrir esta carpeta'))
                      : lista.isEmpty
                      ? _Aviso(tr('Carpeta vacía'))
                      : ListView.builder(
                          itemCount: lista.length,
                          itemExtent: 52,
                          itemBuilder: (_, i) {
                            final e = lista[i];
                            final fila = _Fila(
                              e,
                              sel.contains(e.ruta),
                              alMarcar: () =>
                                  setState(() => sel.contains(e.ruta) ? sel.remove(e.ruta) : sel.add(e.ruta)),
                              alAbrir: e.esCarpeta ? () => abrir(e.ruta) : null,
                            );
                            final lleva = sel.contains(e.ruta) ? arrastre : [e];
                            return Draggable<_Carga>(
                              data: _Carga(pc, lleva),
                              dragAnchorStrategy: pointerDragAnchorStrategy,
                              affinity: Axis.horizontal,
                              feedback: Material(
                                color: C.menta,
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  child: Text(
                                    lleva.length == 1 ? e.nombre : tr('{n} elementos', {'n': lleva.length}),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: C.noche,
                                      fontFamily: 'Inter',
                                    ),
                                  ),
                                ),
                              ),
                              child: fila,
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _flecha(String nombre, bool derecha, VoidCallback? alPulsar) => Tooltip(
    message: nombre,
    child: Opacity(
      opacity: alPulsar == null ? 0.4 : 1,
      child: Material(
        color: derecha ? C.menta : C.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: derecha ? BorderSide.none : const BorderSide(color: Color(0xFF2E3440)),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          onTap: alPulsar,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: Trazo(
                derecha ? '<path d="M4 12h15M13 6l6 6-6 6"/>' : '<path d="M20 12H5M11 6l-6 6 6 6"/>',
                color: derecha ? C.noche : C.nube,
                grosor: 2.2,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  static String? _padrePc(String d) {
    if (d.isEmpty) return null;
    if (RegExp(r'^[A-Za-z]:\\?$').hasMatch(d)) return '';
    final p = d.substring(0, d.lastIndexOf('\\'));
    return p.endsWith(':') ? '$p\\' : p;
  }

  @override
  Widget build(BuildContext context) {
    final padre = _padrePc(s.carpetaPc);
    final selPc = (_pc ?? []).where((e) => _selPc.contains(e.ruta));
    final selTel = (_tel ?? []).where((e) => _selTel.contains(e.ruta));
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 28, 40, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cabecera(),
          SelectorTelefono(s),
          const SizedBox(height: 18),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _panel(
                  pc: true,
                  titulo: tr('Este PC'),
                  ruta: s.carpetaPc,
                  lista: _pc,
                  cargando: _cargaPc,
                  sel: _selPc,
                  abrir: _abrirPc,
                  subir: padre == null ? null : () => _abrirPc(padre),
                ),
                SizedBox(
                  width: 72,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _flecha(
                        tr('Enviar seleccionados al teléfono'),
                        true,
                        t == null || selPc.isEmpty ? null : () => _enviar(selPc.toList()),
                      ),
                      const SizedBox(height: 12),
                      _flecha(
                        tr('Copiar seleccionados al PC'),
                        false,
                        t == null || selTel.isEmpty || s.carpetaPc.isEmpty ? null : () => _traer(selTel.toList()),
                      ),
                    ],
                  ),
                ),
                _panel(
                  pc: false,
                  titulo: t?.titulo ?? tr('Teléfono'),
                  ruta: _carpetaTel.replaceFirst('/sdcard', tr('Almacenamiento interno')).replaceAll('/', ' › '),
                  lista: _tel,
                  cargando: _cargaTel,
                  sel: _selTel,
                  abrir: _abrirTel,
                  subir: t == null || _carpetaTel == '/sdcard'
                      ? null
                      : () => _abrirTel(_carpetaTel.substring(0, _carpetaTel.lastIndexOf('/'))),
                  extra: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final (n, d) in _accesos)
                          InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: t == null ? null : () => _abrirTel(d),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: _carpetaTel == d ? C.mentaFondo : const Color(0xFF232833),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                tr(n),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: _carpetaTel == d ? C.menta : const Color(0xFFC9CED6),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          PanelTransferencias(s.transferencias),
        ],
      ),
    );
  }
}

class _Aviso extends StatelessWidget {
  const _Aviso(this.texto);
  final String texto;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        texto,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, color: C.texto2),
      ),
    ),
  );
}

Color _tinte(String ext) => switch (ext) {
  'mp4' || 'mkv' || 'mov' || 'webm' || '3gp' => const Color(0xFFFF8A8E),
  'jpg' || 'jpeg' || 'png' || 'gif' || 'webp' || 'heic' || 'doc' || 'docx' => const Color(0xFF6EA8FF),
  'pdf' || 'ppt' || 'pptx' => C.aviso,
  'apk' || 'xls' || 'xlsx' => C.menta,
  'zip' || 'rar' || '7z' || 'mp3' || 'm4a' || 'ogg' || 'opus' || 'wav' => const Color(0xFFC9A2FF),
  _ => C.texto2,
};

class _Fila extends StatelessWidget {
  const _Fila(this.e, this.marcada, {required this.alMarcar, this.alAbrir});
  final Entrada e;
  final bool marcada;
  final VoidCallback alMarcar;
  final VoidCallback? alAbrir;

  @override
  Widget build(BuildContext context) {
    final ext = extension(e.nombre);
    return Ink(
      color: marcada ? const Color(0xFF1F2A2A) : null,
      child: InkWell(
        onTap: alAbrir ?? alMarcar,
        child: Row(
          children: [
            InkWell(
              onTap: alMarcar,
              child: SizedBox(
                width: 48,
                height: 52,
                child: Center(
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: marcada ? C.menta : Colors.transparent,
                      border: Border.all(color: marcada ? C.menta : const Color(0xFF3A4150), width: 2),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                ),
              ),
            ),
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: e.esCarpeta ? const Color(0xFF232833) : _tinte(ext),
                borderRadius: BorderRadius.circular(8),
              ),
              child: e.esCarpeta
                  ? const Trazo(Iconos.archivos, tam: 16, color: C.nube)
                  : Text(
                      ext.length > 4 || ext.isEmpty ? '···' : ext.toUpperCase(),
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: C.noche),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(e.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
            ),
            const SizedBox(width: 8),
            if (!e.esCarpeta) Text(tamano(e.bytes), style: const TextStyle(fontSize: 12, color: C.texto2)),
            const SizedBox(width: 16),
          ],
        ),
      ),
    );
  }
}

class Barra extends StatelessWidget {
  const Barra(this.valor, this.color, {super.key});
  final double valor;
  final Color color;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(3),
    child: LinearProgressIndicator(value: valor.clamp(0, 1), minHeight: 6, color: color, backgroundColor: C.borde),
  );
}

class PanelTransferencias extends StatelessWidget {
  const PanelTransferencias(this.t, {super.key});
  final Transferencias t;

  (String, Color) _estado(Transferencia x) => switch (x.estado) {
    EstadoT.espera => (tr('En espera'), C.texto2),
    EstadoT.copiando => (
      '${(x.fraccion * 100).round()} %${x.velocidad > 0 ? ' · ${tamano(x.velocidad.round())}/s' : ''}',
      const Color(0xFFC9CED6),
    ),
    EstadoT.instalando => (tr('Instalando…'), const Color(0xFFC9CED6)),
    EstadoT.listo => (x.apk ? tr('Instalada') : tr('Listo'), C.menta),
    EstadoT.error => (x.motivo, const Color(0xFFFF8A8E)),
    EstadoT.cancelado => (tr('Cancelado'), C.texto2),
  };

  Widget _fila(Transferencia x) {
    final (texto, color) = _estado(x);
    return SizedBox(
      height: 44,
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(x.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
          ),
          const SizedBox(width: 16),
          Text(
            x.alTelefono ? tr('PC → Teléfono') : tr('Teléfono → PC'),
            style: const TextStyle(fontSize: 12, color: C.texto2),
          ),
          const SizedBox(width: 16),
          if (x.estado != EstadoT.error)
            Expanded(flex: 2, child: Barra(x.fraccion, x.alTelefono ? C.menta : const Color(0xFF6EA8FF))),
          const SizedBox(width: 16),
          SizedBox(
            width: x.estado == EstadoT.error ? 260 : 120,
            child: Text(
              texto,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 12, color: color),
            ),
          ),
          SizedBox(
            width: 44,
            child: x.activa
                ? IconButton(
                    tooltip: tr('Cancelar'),
                    onPressed: () => t.cancelar(x),
                    icon: const Trazo('<path d="M5 5l14 14M19 5L5 19"/>', tam: 12),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: t,
    builder: (_, _) {
      // Primero lo que está en marcha.
      final l = [...t.lista.where((x) => x.activa).toList().reversed, ...t.lista.where((x) => !x.activa)];
      return Container(
        padding: const EdgeInsets.fromLTRB(20, 4, 8, 8),
        decoration: BoxDecoration(
          color: C.grafito,
          border: Border.all(color: C.borde),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t.lista.any((x) => x.activa)
                          ? tr('Transferencias · faltan {n}', {'n': t.lista.where((x) => x.activa).length})
                          : tr('Transferencias'),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (t.lista.any((x) => !x.activa))
                    TextButton(
                      onPressed: t.limpiar,
                      child: Text(tr('Limpiar lista'), style: TextStyle(fontSize: 13, color: C.texto2)),
                    ),
                ],
              ),
            ),
            if (l.isEmpty)
              Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text(tr('Aún no has copiado nada'), style: TextStyle(fontSize: 13, color: C.texto2)),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 100),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: l.length,
                  itemExtent: 44,
                  itemBuilder: (_, i) => _fila(l[i]),
                ),
              ),
          ],
        ),
      );
    },
  );
}
