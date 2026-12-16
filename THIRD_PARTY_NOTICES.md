# Avisos de terceros

HF Mirror (© 2026 Hermanos Florez Dev S.A.S., licencia Apache 2.0) incluye o usa los componentes de abajo. El repositorio no contiene sus binarios: `scripts/setup.ps1` los descarga en las versiones exactas indicadas y verifica su SHA-256. El instalador sí los incluye, sin modificar, junto con sus licencias (carpeta `licencias\` de la instalación y pantalla **Ajustes → Acerca de**).

## scrcpy-server 5.0.1

- Autores: Genymobile y Romain Vimont — https://github.com/Genymobile/scrcpy
- Licencia: **Apache License 2.0**
- Uso: el archivo `scrcpy-server-v5.0.1` se redistribuye **sin modificar**. Se sube al teléfono por ADB y se borra al desconectar. El cliente de HF Mirror (`native/hf_core`) es una implementación propia del protocolo de esa versión; tomó como referencia el código de scrcpy (por ejemplo `app/src/recorder.c`).
- Texto de la licencia: [`app/assets/licencias/scrcpy.txt`](app/assets/licencias/scrcpy.txt)

```
Copyright (C) 2018 Genymobile
Copyright (C) 2018-2026 Romain Vimont

Licensed under the Apache License, Version 2.0
```

## FFmpeg 8.1.4 (libavcodec, libavformat, libavutil, libswresample)

- Proyecto: https://ffmpeg.org
- Compilación: BtbN/FFmpeg-Builds, `ffmpeg-n8.1.4-win64-lgpl-shared-8.1` (variante **LGPL**, sin componentes GPL ni *nonfree*)
- Licencia: **GNU Lesser General Public License v3** (la variante LGPL de BtbN activa `--enable-version3`)
- Uso: **enlace dinámico**. Las DLL `avcodec-62.dll`, `avformat-62.dll`, `avutil-60.dll` y `swresample-6.dll` se entregan **sin modificar** junto a la app y se pueden reemplazar por otra compilación compatible.
- Código fuente: https://github.com/FFmpeg/FFmpeg/tree/n8.1.4 — scripts de compilación: https://github.com/BtbN/FFmpeg-Builds
- Texto de la licencia: [`app/assets/licencias/ffmpeg.txt`](app/assets/licencias/ffmpeg.txt)

## Android SDK Platform-Tools 37.0.3 (adb)

- Autor: The Android Open Source Project — https://developer.android.com/tools/releases/platform-tools
- Licencia: **Apache License 2.0** y las licencias de sus componentes (incluidas en el aviso de platform-tools)
- Uso: se redistribuyen sin modificar `adb.exe`, `AdbWinApi.dll` y `AdbWinUsbApi.dll`.
- Texto de la licencia: [`app/assets/licencias/adb.txt`](app/assets/licencias/adb.txt)

## Fuente Inter

- Autores: The Inter Project Authors — https://github.com/rsms/inter
- Licencia: **SIL Open Font License 1.1**
- Texto de la licencia: [`app/assets/fonts/Inter-OFL.txt`](app/assets/fonts/Inter-OFL.txt)

## Fuente Space Grotesk

- Autores: The Space Grotesk Project Authors — https://github.com/floriankarsten/space-grotesk
- Licencia: **SIL Open Font License 1.1**
- Texto de la licencia: [`app/assets/fonts/SpaceGrotesk-OFL.txt`](app/assets/fonts/SpaceGrotesk-OFL.txt)

## Biblioteca de Visual C++ (msvcp140, vcruntime140)

El instalador incluye estas DLL, que Microsoft permite redistribuir con Visual Studio («Distributable Code»). Son © Microsoft Corporation.

## Paquetes de Dart y Flutter

Flutter (BSD-3-Clause) y los paquetes de `pub.dev` que aparecen en `app/pubspec.yaml` y `native/hf_core/pubspec.yaml` tienen sus propias licencias (BSD, MIT o Apache 2.0). Se pueden ver con `flutter pub deps` y dentro de la app.

---

Android es una marca de Google LLC. HF Mirror no está afiliado a Google, Genymobile ni el proyecto FFmpeg, ni cuenta con su respaldo.
