import 'package:material_ui/material_ui.dart';
import 'package:window_manager/legacy.dart';

import 'l10n/idioma.dart';
import 'screens/archivos.dart';
import 'screens/ajustes.dart';
import 'screens/autorizar.dart';
import 'screens/conectado.dart';
import 'screens/fotos.dart';
import 'screens/grabaciones.dart';
import 'screens/herramientas.dart';
import 'screens/inicio.dart';
import 'screens/portapapeles.dart';
import 'services/actualizaciones.dart';
import 'services/ajustes.dart';
import 'services/telefonos.dart';
import 'theme/tema.dart';
import 'widgets/acerca.dart';
import 'widgets/marco.dart';

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  await windowManager.ensureInitialized();
  // 1280 × 800 del diseño, o menos si la pantalla es pequeña.
  final d = WidgetsBinding.instance.platformDispatcher.displays.first;
  final pantalla = d.size / d.devicePixelRatio;
  final opciones = WindowOptions(
    title: 'HF Mirror',
    size: Size((pantalla.width - 40).clamp(960, 1280).toDouble(), (pantalla.height - 110).clamp(600, 800).toDouble()),
    minimumSize: const Size(960, 600),
    center: true,
    titleBarStyle: TitleBarStyle.hidden,
    backgroundColor: C.noche,
  );
  final ajustes = Ajustes()..cargar(Ajustes.porDefecto());
  ponerIdioma(ajustes.idioma);
  // --recuperar: la app se cerró por un fallo y se abrió sola de nuevo.
  final recuperada = args.contains('--recuperar');
  final oculta = !recuperada && args.contains('--bandeja') && ajustes.conWindows;
  windowManager.waitUntilReadyToShow(opciones, () async {
    if (!oculta) await windowManager.show();
  });
  runApp(HfMirrorApp(ajustes, recuperada: recuperada));
}

class HfMirrorApp extends StatefulWidget {
  const HfMirrorApp(this.ajustes, {this.recuperada = false, super.key});
  final Ajustes ajustes;
  final bool recuperada;
  @override
  State<HfMirrorApp> createState() => _HfMirrorAppState();
}

class _HfMirrorAppState extends State<HfMirrorApp> {
  late final servicio = Telefonos(widget.ajustes);
  final _navegador = GlobalKey<NavigatorState>();
  final _mensajes = GlobalKey<ScaffoldMessengerState>();
  bool _avisando = false;
  int seccion = 0;

  @override
  void initState() {
    super.initState();
    if (widget.recuperada) {
      servicio.recuperar(); // antes de empezar(): luego la lista de ventanas se reinicia
      WidgetsBinding.instance.addPostFrameCallback((_) => _avisoRecuperada());
    }
    servicio.empezar();
    servicio.alMostrar = _mostrar;
    servicio.actualizaciones.addListener(_version);
    servicio.grabaciones.addListener(() => mounted ? setState(() {}) : null);
    servicio.alPedirAjustes = () async {
      setState(() => seccion = secciones.length - 1);
      await _mostrar();
    };
  }

  Future<void> _version() async {
    final ctx = _navegador.currentContext;
    if (_avisando || ctx == null || servicio.actualizaciones.estado != EstadoAct.hay) return;
    _avisando = true;
    await showDialog<void>(context: ctx, barrierDismissible: false, builder: (_) => AvisoActualizacion(servicio));
    _avisando = false;
  }

  void _avisoRecuperada() => _mensajes.currentState?.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      width: 560,
      duration: const Duration(seconds: 10),
      backgroundColor: C.grafito,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: C.borde),
      ),
      content: Text(
        tr('HF Mirror se cerró por un error y se abrió de nuevo solo. Tus teléfonos se vuelven a conectar.'),
        style: const TextStyle(color: C.nube, fontSize: 13),
      ),
    ),
  );

  Future<void> _mostrar() async {
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  void dispose() {
    servicio.dispose();
    super.dispose();
  }

  Widget _contenido() {
    if (seccion == 4) return PantallaGrabaciones(servicio.grabaciones);
    if (seccion == 1) return PantallaArchivos(servicio, servicio.actual);
    if (seccion == 2) return PantallaFotos(servicio, servicio.actual);
    if (seccion == 3) return PantallaPortapapeles(servicio);
    if (seccion == 5) return PantallaHerramientas(servicio, alVerGrabaciones: () => setState(() => seccion = 4));
    if (seccion == 6) return PantallaAjustes(servicio);
    final t = servicio.actual;
    if (t == null) return PantallaInicio(servicio);
    if (servicio.conectados.isEmpty && t.estado == 'unauthorized') return PantallaAutorizar(servicio, t);
    if (servicio.conectados.isEmpty) return PantallaInicio(servicio);
    return PantallaConectado(servicio, alVerGrabaciones: () => setState(() => seccion = 4));
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'HF Mirror',
    navigatorKey: _navegador,
    scaffoldMessengerKey: _mensajes,
    theme: tema,
    home: Scaffold(
      body: ListenableBuilder(
        listenable: servicio,
        // La clave con el idioma rehace toda la pantalla al cambiarlo.
        builder: (_, _) => Column(
          key: ValueKey(idiomaActivo),
          children: [
            const BarraTitulo(),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Menu(
                    elegida: seccion,
                    telefono: servicio.actual,
                    cuantos: servicio.conectados.length,
                    alElegir: (i) => setState(() => seccion = i),
                  ),
                  Expanded(child: _contenido()),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
