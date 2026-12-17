import 'dart:typed_data';

import 'package:hf_core/hf_core.dart';
import 'package:material_ui/material_ui.dart';

import '../services/contenido.dart';
import '../services/telefonos.dart';
import '../services/transferencias.dart';
import '../theme/tema.dart';
import '../widgets/comunes.dart';
import '../widgets/conectar.dart';
import 'archivos.dart';
import '../l10n/idioma.dart';

const _filtros = ['Todo', 'Fotos', 'Videos', 'Capturas'];
const _meses = [
  'Enero',
  'Febrero',
  'Marzo',
  'Abril',
  'Mayo',
  'Junio',
  'Julio',
  'Agosto',
  'Septiembre',
  'Octubre',
  'Noviembre',
  'Diciembre',
];

String grupoDe(DateTime f, DateTime hoy) {
  final d = DateTime(hoy.year, hoy.month, hoy.day).difference(DateTime(f.year, f.month, f.day)).inHours;
  final dias = (d / 24).round();
  if (dias <= 0) return tr('Hoy');
  if (dias == 1) return tr('Ayer');
  if (dias < 7) return tr('Esta semana');
  return '${tr(_meses[f.month - 1])} ${f.year}';
}

/// Pantalla 10: galería del teléfono.
class PantallaFotos extends StatefulWidget {
  const PantallaFotos(this.servicio, this.t, {super.key});
  final Telefonos servicio;
  final Telefono? t;

  @override
  State<PantallaFotos> createState() => _PantallaFotosState();
}

class _PantallaFotosState extends State<PantallaFotos> {
  String? _serial;
  List<Medio>? _medios;
  List<(String, List<Medio>)> _grupos = [];
  bool _cargando = false, _fallo = false;
  int _filtro = 0;
  final _sel = <Medio>{};

  Telefono? get t => widget.t != null && widget.t!.conectado ? widget.t : null;

  @override
  void initState() {
    super.initState();
    _telefono();
  }

  @override
  void didUpdateWidget(PantallaFotos v) {
    super.didUpdateWidget(v);
    _telefono();
  }

  void _telefono() {
    if (t?.serial == _serial) return;
    _serial = t?.serial;
    _sel.clear();
    _medios = _serial == null ? null : widget.servicio.medios[_serial];
    _agrupar();
    if (_serial != null) _cargar();
  }

  Future<void> _cargar() async {
    final serial = _serial!;
    setState(() {
      _cargando = true;
      _fallo = false;
    });
    final l = await listarMedios(serial);
    if (!mounted || serial != _serial) return;
    setState(() {
      _cargando = false;
      _fallo = l == null;
      if (l != null) {
        _medios = widget.servicio.medios[serial] = l;
        final marcados = _sel.map((m) => m.id).toSet();
        _sel
          ..clear()
          ..addAll(l.where((m) => marcados.contains(m.id)));
        _agrupar();
      }
    });
  }

  void _agrupar() {
    final hoy = DateTime.now();
    final g = <(String, List<Medio>)>[];
    for (final m in _medios ?? const <Medio>[]) {
      if (_filtro == 1 && (m.video || m.captura) || _filtro == 2 && !m.video || _filtro == 3 && !m.captura) continue;
      final n = grupoDe(m.fecha, hoy);
      if (g.isEmpty || g.last.$1 != n) g.add((n, []));
      g.last.$2.add(m);
    }
    _grupos = g;
  }

  Future<void> _copiar() async {
    final serial = _serial;
    if (serial == null) return;
    final carpeta = '${await HfCore.carpetaDescargas()}\\HF Mirror';
    widget.servicio.transferencias.traer(serial, [for (final m in _sel) (ruta: m.ruta, bytes: m.bytes)], carpeta);
    if (mounted) setState(_sel.clear);
  }

  Widget _cabecera() => Wrap(
    spacing: 16,
    runSpacing: 12,
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Fotos y videos'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
          SizedBox(height: 4),
          Text(
            tr('La galería del teléfono, lista para copiar al PC en su calidad original.'),
            style: TextStyle(fontSize: 13, color: C.texto2),
          ),
        ],
      ),
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: C.panel, borderRadius: BorderRadius.circular(10)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < _filtros.length; i++)
              Material(
                color: i == _filtro ? const Color(0xFF262D39) : Colors.transparent,
                borderRadius: BorderRadius.circular(7),
                child: InkWell(
                  borderRadius: BorderRadius.circular(7),
                  onTap: () => setState(() {
                    _filtro = i;
                    _agrupar();
                  }),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Text(
                      tr(_filtros[i]),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: i == _filtro ? FontWeight.w600 : FontWeight.w400,
                        color: i == _filtro ? C.nube : C.texto2,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );

  Widget _barraSeleccion() => Container(
    padding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
    decoration: BoxDecoration(
      color: C.mentaFondo,
      border: Border.all(color: const Color(0xFF1F4A37)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '${_sel.length == 1 ? tr('1 seleccionado') : tr('{n} seleccionados', {'n': _sel.length})} · '
            '${tamano(_sel.fold(0, (a, m) => a + m.bytes))}',
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xFFCFF5E3)),
          ),
        ),
        Boton(tr('Quitar selección'), alPulsar: () => setState(_sel.clear)),
        const SizedBox(width: 12),
        Boton(tr('Copiar al PC'), principal: true, alPulsar: t == null ? null : _copiar),
      ],
    ),
  );

  Widget _vacio() {
    final (texto, boton) = t == null
        ? (tr('Conecta el teléfono para ver su galería'), false)
        : _fallo
        ? (tr('No se pudo leer la galería del teléfono'), true)
        : _medios == null || _cargando
        ? (tr('Leyendo la galería…'), false)
        : (tr('No hay nada para mostrar'), false);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(texto, style: const TextStyle(fontSize: 14, color: C.texto2)),
          if (boton) ...[const SizedBox(height: 16), Boton(tr('Intentar de nuevo'), alPulsar: _cargar)],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(40, 28, 40, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _cabecera(),
        SelectorTelefono(widget.servicio),
        const SizedBox(height: 18),
        if (_sel.isNotEmpty) ...[_barraSeleccion(), const SizedBox(height: 18)],
        Expanded(
          child: _grupos.isEmpty
              ? _vacio()
              : CustomScrollView(
                  slivers: [
                    for (final (n, l) in _grupos) ...[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Text(
                            n,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: C.texto2),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.only(bottom: 18),
                        sliver: SliverGrid.builder(
                          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 140,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                          itemCount: l.length,
                          itemBuilder: (_, i) => _Celda(
                            l[i],
                            widget.servicio.miniaturas(_serial!),
                            _sel.contains(l[i]),
                            () => setState(() => _sel.contains(l[i]) ? _sel.remove(l[i]) : _sel.add(l[i])),
                            key: ValueKey(l[i].id),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
        ListenableBuilder(
          listenable: widget.servicio.transferencias,
          builder: (_, _) => widget.servicio.transferencias.lista.isEmpty
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: PanelTransferencias(widget.servicio.transferencias),
                ),
        ),
      ],
    ),
  );
}

class _Celda extends StatefulWidget {
  const _Celda(this.m, this.minis, this.marcada, this.alPulsar, {super.key});
  final Medio m;
  final Miniaturas minis;
  final bool marcada;
  final VoidCallback alPulsar;

  @override
  State<_Celda> createState() => _CeldaState();
}

class _CeldaState extends State<_Celda> {
  Uint8List? _d;

  @override
  void initState() {
    super.initState();
    _d = widget.minis.lista(widget.m.id);
    if (!widget.minis.tiene(widget.m.id)) {
      widget.minis.pedir(widget.m).then((d) {
        if (mounted) setState(() => _d = d);
      });
    }
  }

  @override
  void dispose() {
    widget.minis.olvidar(widget.m.id);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: widget.marcada,
    label: widget.m.video ? tr('Video') : tr('Foto'),
    child: GestureDetector(
      onTap: widget.alPulsar,
      child: Container(
        clipBehavior: Clip.antiAlias,
        foregroundDecoration: BoxDecoration(
          border: widget.marcada ? Border.all(color: C.menta, width: 3) : null,
          borderRadius: BorderRadius.circular(10),
        ),
        decoration: BoxDecoration(color: C.grafito, borderRadius: BorderRadius.circular(10)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_d != null)
              Image.memory(
                _d!,
                fit: BoxFit.cover,
                cacheWidth: 220,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            Positioned(
              top: 8,
              left: 8,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: widget.marcada ? C.menta : const Color(0x590E1014),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
            if (widget.m.video)
              Positioned(
                right: 6,
                bottom: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xD90E1014), borderRadius: BorderRadius.circular(5)),
                  child: Text(
                    '▶ ${widget.m.duracion}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
