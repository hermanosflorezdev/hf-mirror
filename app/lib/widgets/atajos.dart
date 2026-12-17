import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/ajustes.dart';
import '../services/telefonos.dart';
import '../theme/tema.dart';
import 'comunes.dart';
import '../l10n/idioma.dart';

/// Tecla virtual de Windows: letras, números y F1–F12. 0 si es otra.
int teclaVirtual(LogicalKeyboardKey k) {
  final n = k.keyLabel.toUpperCase();
  if (n.length == 1 && RegExp('[A-Z0-9]').hasMatch(n)) return n.codeUnitAt(0);
  final f = RegExp(r'^F(\d{1,2})$').firstMatch(n);
  final i = f == null ? 0 : int.parse(f[1]!);
  return i >= 1 && i <= 12 ? 0x6F + i : 0;
}

Future<void> editarAtajos(BuildContext context, Telefonos s) =>
    showDialog<void>(context: context, builder: (_) => _Atajos(s));

class _Atajos extends StatefulWidget {
  const _Atajos(this.s);
  final Telefonos s;
  @override
  State<_Atajos> createState() => _AtajosState();
}

class _AtajosState extends State<_Atajos> {
  Accion? _esperando;
  String _error = '';
  final _foco = FocusNode();
  List<int> get _actuales => widget.s.ajustes.atajos;

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  KeyEventResult _tecla(FocusNode _, KeyEvent e) {
    final accion = _esperando;
    if (accion == null || e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.escape) {
      setState(() => _esperando = null);
      return KeyEventResult.handled;
    }
    final t = HardwareKeyboard.instance;
    if (const [
      LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.controlRight, //
      LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.shiftRight,
      LogicalKeyboardKey.altLeft, LogicalKeyboardKey.altRight,
    ].contains(e.logicalKey)) {
      return KeyEventResult.handled;
    }
    final c = teclaVirtual(e.logicalKey) | (t.isControlPressed ? 0x100 : 0) | (t.isShiftPressed ? 0x200 : 0);
    final error = t.isAltPressed ? tr('Alt no se puede usar.') : errorAtajo(c, accion, _actuales);
    if (error == null) widget.s.cambiarComunes((a) => a.atajos = [...a.atajos]..[accion.index] = c);
    setState(() {
      _error = error ?? '';
      if (error == null) _esperando = null;
    });
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _foco,
    autofocus: true,
    onKeyEvent: _tecla,
    child: AlertDialog(
      backgroundColor: C.grafito,
      title: Text(tr('Atajos de teclado'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Funcionan en la ventana del teléfono. Pulsa uno para cambiarlo.'),
              style: TextStyle(fontSize: 13, color: C.texto2),
            ),
            const SizedBox(height: 12),
            for (final a in Accion.values)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  _foco.requestFocus();
                  setState(() {
                    _esperando = a;
                    _error = '';
                  });
                },
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      Expanded(child: Text(a.nombre, style: const TextStyle(fontSize: 14))),
                      Text(
                        _esperando == a ? tr('Pulsa las teclas…') : textoAtajo(_actuales[a.index]),
                        style: TextStyle(fontSize: 14, color: _esperando == a ? C.aviso : C.menta),
                      ),
                    ],
                  ),
                ),
              ),
            SizedBox(
              height: 24,
              child: Text(_error, style: const TextStyle(fontSize: 13, color: C.aviso)),
            ),
          ],
        ),
      ),
      actions: [
        Boton(
          tr('Restablecer'),
          alPulsar: () {
            widget.s.cambiarComunes((a) => a.atajos = [for (final x in Accion.values) x.normal]);
            setState(() {
              _esperando = null;
              _error = '';
            });
          },
        ),
        Boton(tr('Listo'), principal: true, alPulsar: () => Navigator.pop(context)),
      ],
    ),
  );
}
