# HF Mirror — especificación del proyecto

Programa para **Windows** de Hermanos Florez Dev S.A.S. que muestra, controla y graba la pantalla de un teléfono **Android** conectado por **USB**, y sincroniza portapapeles y archivos entre PC y teléfono. Se entrega **gratis a nuestros clientes**.

## Reglas que no se negocian

1. **100 % local.** Sin servidor, sin panel, sin API, sin cuentas, sin telemetría. Todo funciona sin internet.
   - Única excepción: el chequeo opcional de actualizaciones (ver «Actualizaciones»). Si no hay internet, falla en silencio y nada se bloquea.
2. **Fluidez primero.** La vista del teléfono debe sentirse como el teléfono real: objetivo **≤ 70 ms** de latencia de punta a punta y **60 fps** estables (120 fps si el teléfono los da).
3. **Grabar no puede bajar la fluidez.** La grabación **no recodifica**: se copian los mismos paquetes H.264/H.265 que llegan del teléfono a un MP4 (remux).
4. **Nada que instalar en el teléfono**: solo activar la depuración USB. El servidor se sube por ADB y se borra al desconectar.
5. Interfaz en **español** e **inglés**: sigue el idioma de Windows y se cambia en Ajustes. Cada texto va en español dentro de `tr('…')` con su traducción en `app/lib/l10n/en.dart`.

## Arquitectura

Es el mismo enfoque probado de **scrcpy** (Apache 2.0, se permite uso comercial; incluir su licencia y créditos en «Acerca de»).

```
Teléfono (Android)                          PC (Windows)
┌──────────────────────┐   USB (ADB)   ┌────────────────────────────────┐
│ scrcpy-server.jar    │ ── video ───► │ núcleo C++ (plugin)            │
│ (sin modificar)      │ ── audio ───► │  • decodifica en GPU (D3D11VA) │──► textura → ventana del teléfono
│ captura + codifica   │               │  • remux a MP4 (sin recodificar)│──► archivo .mp4
│ por hardware         │ ◄─ control ── │  • control: toques, teclas,    │
└──────────────────────┘               │    portapapeles                │
                                       └────────────────────────────────┘
                                                   ▲
                                       Interfaz Flutter (Windows)
```

- **Interfaz:** Flutter (solo Windows).
- **Núcleo:** plugin nativo **C++** (Flutter Windows plugin) con:
  - **ADB:** incluir `adb.exe` + DLLs (platform-tools) dentro de la app.
  - **Cliente del protocolo scrcpy:** reutilizar **`scrcpy-server` sin cambios** y fijar su versión exacta. Antes de escribir el cliente, **lee la documentación y el código de scrcpy de ESA misma versión** (`doc/develop.md`, `app/src/` y `server/`) para sacar el protocolo exacto: arranque por `app_process`, `adb forward`, sockets de video, audio y control, cabeceras de paquetes y mensajes de control. No asumas el protocolo de memoria: cambia entre versiones.
  - **FFmpeg (libavcodec / libavformat):** decodificación con **D3D11VA** y remux a MP4/MKV. Usa la grabación de scrcpy (`recorder.c`) como referencia.
  - **Render:** textura D3D11 compartida con Flutter (`FlutterDesktopGpuSurfaceDescriptor`, tipo DXGI shared handle), sin copias por CPU. Conversión NV12 → BGRA en GPU.
- **Ventana del teléfono = ventana emergente aparte** de la ventana principal. Haz un *spike* en la Fase 0 y mide la latencia de estas opciones:
  - (a) Segunda ventana Flutter (p. ej. `desktop_multi_window`) que consuma la textura del núcleo.
  - (b) Ventana Win32 nativa con swapchain D3D11 propia, con la barra de botones lateral.
  - Elige la de menor latencia y explica por qué.

## Funciones

### Núcleo (v1)
| Función | Cómo |
|---|---|
| Detectar el teléfono, pedir autorización y reconectar | `adb devices` / `track-devices`; estados: sin dispositivo → esperando permiso → conectado |
| Espejo en vivo | scrcpy-server → decodificación en GPU → textura |
| Control con mouse y teclado | mensajes de control de scrcpy (toque, deslizar, rueda, teclas, texto) |
| Botones Atrás / Inicio / Recientes / Volumen / Girar / Pantalla completa | mensajes de control / keyevents |
| Apagar la pantalla del teléfono mientras se refleja | mensaje de control de scrcpy (display power) |
| Calidad: Fluido 720p60 · Equilibrado 1080p60 · Máxima (nativa, hasta 120 fps) | parámetros del servidor: max size, fps, bitrate, códec |
| **Grabar pantalla** (MP4, sin recodificar, sin afectar la vista en vivo) | remux de los paquetes ya codificados; hilo aparte; sin bloquear el render |
| **Mostrar toques/gestos en la grabación** | al iniciar: `settings put system show_touches 1`; al terminar o desconectar, **restaurar el valor original** |
| Audio del teléfono (Android 11+) | socket de audio de scrcpy; se mete en el mismo MP4 |
| Captura de pantalla | último cuadro decodificado → PNG, y copiado al portapapeles de Windows |
| Portapapeles **texto** PC ↔ teléfono | mensajes set/get clipboard de scrcpy + escuchar el portapapeles de Windows |
| Archivos PC ↔ teléfono | `adb push` / `adb pull`, con cola, progreso y velocidad; explorador del teléfono vía `adb shell` |
| Arrastrar archivos a la ventana del teléfono | fotos y videos → `DCIM`/`Pictures` + escaneo de medios; `.apk` → `adb install`; el resto → `Download` |
| Fotos y videos del teléfono | listar desde MediaStore (`content query` vía adb shell) + miniaturas; copiar al PC en calidad original |
| Instalar APK | `adb install -r` |
| Info del teléfono | batería, temperatura, almacenamiento, modelo, versión de Android (`dumpsys`, `getprop`, `df`) |
| Wi-Fi local (sin internet) | `adb tcpip 5555` + `adb connect <ip>`; se activa una vez con el cable |
| Varios teléfonos | una instancia del núcleo y una ventana por dispositivo |
| Atajos | Ctrl+R grabar, Ctrl+S captura, Ctrl+H inicio, Ctrl+B atrás, F11 pantalla completa (personalizables) |
| Ventana del teléfono siempre encima | opción con pin en su barra de título |

### Fase posterior (no hacer en v1)
- **Portapapeles con imágenes:** Android no permite poner una imagen en su portapapeles solo con ADB; necesita una app compañera. En v1 el portapapeles es solo texto y enlaces, y la pantalla de Portapapeles del diseño debe reflejarlo.
- **Notificaciones del teléfono en Windows:** necesita una app compañera.
- **Cámara del teléfono como webcam:** necesita un driver de cámara virtual en Windows.

## Actualizaciones (opcional y estático)

En `https://hermanosflorez.com/hfmirror/` habrá un `version.json` y el instalador:

```json
{
  "version": "1.2.0",
  "url": "https://hermanosflorez.com/hfmirror/HFMirror-Setup-1.2.0.exe",
  "sha256": "…",
  "obligatoria": false,
  "notas": "- Cambio 1\n- Cambio 2"
}
```

Al abrir (y cada 24 h):
1. Lee el JSON y compara con `pub_semver`.
2. Si hay versión nueva, muestra un aviso con las notas y los botones **Actualizar** / **Más tarde**.
3. Al actualizar: descarga a `%TEMP%`, verifica el `sha256` (paquete `crypto`), ejecuta el instalador con `/VERYSILENT` y cierra la app.
4. Sin internet: no muestra nada.

El instalador se hace con **Inno Setup**: incluye la app, `adb`, las DLL de FFmpeg y `scrcpy-server`, crea un acceso directo y reabre la app al terminar.

## Diseño (carpeta `diseno/`)

Las pantallas están en `diseno/*.dc.html`. Son HTML de un editor de diseño: **léelas como referencia visual** (estructura, textos, colores, tamaños), no como código para copiar. `diseno/README.md` dice qué pantalla es cada archivo. Respeta textos, jerarquía y estados.

- **Ventana principal:** barra de título propia (min / max / cerrar). Menú lateral: Dispositivo, Archivos, Fotos y videos, Portapapeles, Grabaciones, Herramientas, Ajustes. Abajo del menú, el estado del teléfono.
- **Ventana emergente del teléfono:**
  - **Barra de título:** modelo del teléfono, fps y latencia en vivo, pin de siempre encima, minimizar y cerrar.
  - **Barra lateral de botones:** atrás, inicio, recientes, volumen, girar, captura, enviar archivo, pantalla completa, grabar y ajustes.
  - **Estado grabando:** franja roja con «REC 00:42», calidad y botón Detener.
  - **Estado soltar archivos:** capa encima de la pantalla con «Suelta para enviar al teléfono».

### Marca
- **Nombre:** HF Mirror. Logo en `logo/` (SVG y PNG); `hf-mirror-icono.svg` → `.ico` de la app y del instalador (256, 128, 64, 48, 32, 16).
- **Colores:**
  - Menta `#4ADE9F` (marca y acción principal)
  - Noche `#0E1014` (fondo)
  - Barra de título `#0A0C10`
  - Panel `#14171D`
  - Grafito `#1A1E26` (tarjetas)
  - Borde `#262B35`
  - Nube `#E8EAED` (texto)
  - Texto secundario `#9AA3B2`
  - Grabar `#FF5A5F` (solo para grabación)
  - Aviso `#F5B44A`
- **Tipografía:** Inter para la interfaz; Space Grotesk para el logo y los títulos grandes. Empaca las fuentes en la app (sin cargarlas de internet).
- **Tema:** oscuro, esquinas de 10–16 px, botones con al menos 44 px de área táctil.

## Estructura sugerida

```
hf_mirror/
├── app/                      # Flutter (Windows)
│   └── lib/{screens,widgets,services,theme}/
├── native/hf_core/           # plugin C++ (ADB, protocolo scrcpy, FFmpeg, D3D11, grabación)
├── third_party/{scrcpy-server,platform-tools,ffmpeg}/
├── installer/hfmirror.iss    # Inno Setup
├── diseno/  logo/
└── CLAUDE.md
```

## Fases (avanza una a la vez y prueba en un teléfono real)

0. **Spike de latencia:**
   - Ejecuta el `scrcpy.exe` oficial con `--record` y `--show-touches` para tener una medida de referencia.
   - Haz un prototipo mínimo del núcleo C++ que muestre video.
   - Compara las dos opciones de ventana. Entrega números (fps, latencia).
1. **Núcleo:** ADB incluido, arranque del servidor, video, decodificación en GPU y textura hacia Flutter. Reconexión al desconectar el cable.
2. **Interfaz:** ventana principal (pantallas 1–3 del diseño) y ventana emergente del teléfono (pantalla 4).
3. **Control:** mouse, teclado, botones de navegación, portapapeles de texto y apagar la pantalla.
4. **Grabación:** remux MP4, audio, mostrar toques con restauración del valor original, pantalla Grabaciones.
5. **Archivos:** Archivos, Fotos y videos, soltar sobre la ventana, instalar APK.
6. **Herramientas y Ajustes:** info del teléfono, Wi-Fi local, varios teléfonos, atajos, persistencia de ajustes (archivo JSON local en `%APPDATA%\HF Mirror`).
7. **Empaque:** ícono, instalador Inno Setup, chequeo de actualizaciones y «Acerca de» con licencias (scrcpy Apache 2.0, FFmpeg LGPL: enlazar dinámico).

## Criterios de aceptación
- Con un teléfono a 1080p60 por USB, latencia ≤ 70 ms y sin cuadros perdidos visibles al mover listas.
- Grabar 10 minutos no cambia los fps de la vista en vivo; el MP4 abre en el reproductor de Windows.
- Desconectar y reconectar el cable recupera la sesión sin reiniciar la app.
- Al cerrar la app o desconectar, `show_touches` queda como estaba antes.
- Ninguna petición de red, salvo el `version.json` opcional.
