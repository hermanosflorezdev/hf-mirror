<p align="center">
  <img src="logo/hf-mirror-icono-512.png" alt="HF Mirror" width="120">
</p>

<h1 align="center">HF Mirror</h1>

<p align="center">
  Ve, controla y graba la pantalla de tu teléfono Android desde Windows.<br>
  Por cable USB o por Wi-Fi local. Gratis, sin cuentas y sin internet.
</p>

<p align="center">
  <a href="https://hfmirror.hermanosflorez.com">Sitio web</a> ·
  <a href="../../releases/latest">Descargar</a> ·
  <a href="LICENSE">Licencia Apache 2.0</a>
</p>

<p align="center">
  <a href="README.md">English</a> · <b>Español</b>
</p>

---

HF Mirror es un programa para Windows de **Hermanos Florez Dev S.A.S.** Usa el mismo enfoque probado de [scrcpy](https://github.com/Genymobile/scrcpy): un servidor pequeño que se sube al teléfono por ADB y se borra al desconectar. No hay que instalar nada en el teléfono, solo activar la depuración USB.

<p align="center">
  <img src="docs/capturas/conectado.png" alt="Dos teléfonos conectados" width="800">
</p>

## Funciones

- **Espejo en vivo** con decodificación en GPU (D3D11VA). Apunta a 60 fps y a menos de 70 ms de latencia; llega a 120 fps si el teléfono los da.
- **Control con mouse y teclado**: toques, gestos, rueda, texto con tildes y atajos.
- **Botones** Atrás, Inicio, Recientes, Volumen, Girar y Pantalla completa. Opción para apagar la pantalla del teléfono mientras se refleja.
- **Calidad**: Fluido (720p60), Equilibrado (1080p60) y Máxima (nativa, hasta 120 fps).
- **Grabar pantalla a MP4 sin recodificar**: copia el video tal como llega del teléfono, así que grabar no baja la fluidez. Incluye el audio del teléfono en Android 11 o superior.
- **Mostrar los toques en la grabación**; al terminar, el ajuste del teléfono vuelve a como estaba.
- **Captura de pantalla** a PNG, que también se copia al portapapeles de Windows.
- **Portapapeles de texto compartido** entre el PC y todos los teléfonos conectados.
- **Archivos**: explorador doble PC ↔ teléfono con cola, progreso y velocidad. También puedes arrastrar archivos a la ventana del teléfono; los `.apk` se instalan solos.
- **Fotos y videos** del teléfono, para copiar al PC en su calidad original.
- **Herramientas**: info del teléfono (batería, temperatura, almacenamiento), Wi-Fi local y varios teléfonos a la vez, cada uno en su propia ventana.
- **Recuperación automática**: si algo falla, la app se vuelve a abrir sola y reconecta los teléfonos.
- **100 % local**: no tiene servidor, cuentas ni telemetría. La única conexión opcional es para buscar actualizaciones.

<p align="center">
  <img src="docs/capturas/inicio.png" alt="Pantalla de inicio" width="49%">
  <img src="docs/capturas/portapapeles.png" alt="Portapapeles compartido" width="49%">
</p>
<p align="center">
  <img src="docs/capturas/herramientas.png" alt="Herramientas" width="80%">
</p>

## Requisitos

| | |
|---|---|
| PC | Windows 10 o 11 de 64 bits, con una GPU compatible con Direct3D 11 |
| Teléfono | Android 5.0 o superior (audio: Android 11 o superior) |
| En el teléfono | Opciones de desarrollador → **Depuración USB** activada |
| Conexión | Cable USB de datos, o Wi-Fi local (se activa una vez con el cable o con el código QR de Android 11+) |

## Instalar

Descarga `HFMirror-Setup-x.y.z.exe` desde [Releases](../../releases/latest) y ábrelo. El instalador no es de la Microsoft Store y no está firmado. Por eso Windows puede mostrar «Windows protegió su PC»: elige **Más información → Ejecutar de todas formas**.

## Compilar

### Lo que necesitas

- Windows 10 u 11 de 64 bits.
- [Flutter](https://docs.flutter.dev/get-started/install/windows/desktop) **3.50.1**, con el soporte de escritorio de Windows activado.
- Visual Studio 2022 o posterior, con la carga de trabajo **Desarrollo para el escritorio con C++** (MSVC y Windows SDK).
- [Inno Setup 6](https://jrsoftware.org/isinfo.php), solo para crear el instalador: `winget install JRSoftware.InnoSetup`.

### Pasos

```powershell
git clone https://github.com/hermanosflorezdev/hf-mirror.git
cd hf-mirror

# 1. Descarga scrcpy-server, platform-tools (adb) y FFmpeg en versiones fijas
#    y verifica su SHA-256. Quedan en third_party\ (no se suben al repositorio).
powershell -ExecutionPolicy Bypass -File scripts\setup.ps1

# 2. Ejecuta la app
cd app
flutter pub get
flutter run -d windows

# 3. Pruebas
flutter test
```

Para crear el instalador:

```powershell
powershell -ExecutionPolicy Bypass -File installer\crear.ps1 -Notas "- Cambio 1"
```

El instalador y el `version.json` quedan en `installer\salida\`. Los símbolos de depuración (`.pdb`) quedan en `installer\simbolos\<versión>\`; no se entregan, pero sirven para leer los volcados de fallo que la app guarda en `%APPDATA%\HF Mirror\fallos`.

Las versiones fijas y sus SHA-256 están en [`third_party/VERSIONES.md`](third_party/VERSIONES.md).

### Estructura

```
app/                 Interfaz Flutter (Windows)
native/hf_core/      Plugin C++: ADB, protocolo scrcpy, FFmpeg (D3D11VA), ventanas del teléfono, grabación
  reloj/             Código del pequeño .dex que mide la latencia (third_party/reloj/hf-reloj.dex)
scripts/setup.ps1    Descarga las dependencias de terceros
installer/           Inno Setup (hfmirror.iss) y script de empaque (crear.ps1)
diseno/  logo/       Diseño de referencia y marca
landing/             Sitio web estático (hfmirror.hermanosflorez.com)
```

## Contribuir

Las contribuciones son bienvenidas. Lee [CONTRIBUTING.es.md](CONTRIBUTING.es.md) antes de abrir un *pull request*. Para reportar una vulnerabilidad, sigue [SECURITY.es.md](SECURITY.es.md) y no abras un *issue* público.

Mantenido por Hernan Florez ([@hernanflorezs](https://github.com/hernanflorezs)).

## Licencia

HF Mirror se distribuye bajo la [licencia Apache 2.0](LICENSE). © 2026 Hermanos Florez Dev S.A.S.

Usa software de terceros (scrcpy, FFmpeg, Android platform-tools y las fuentes Inter y Space Grotesk); sus licencias y créditos están en [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). «Android» es una marca de Google LLC. HF Mirror no está afiliado a Google ni a Genymobile.
