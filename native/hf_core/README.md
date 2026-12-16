# hf_core

Plugin nativo (C++, Windows) de HF Mirror. Se encarga de:

- ADB incluido: detectar teléfonos, autorizar, reconectar y Wi-Fi local.
- El protocolo de scrcpy 5.0.1: video, audio y control, con `scrcpy-server` sin modificar.
- Decodificar con FFmpeg en la GPU (D3D11VA) y mostrar el video en una ventana Win32 nativa con swapchain D3D11.
- Grabar a MP4 sin recodificar (remux), tomar capturas, sincronizar el portapapeles de texto y pasar archivos.

`reloj/Reloj.java` es el código del pequeño `third_party/reloj/hf-reloj.dex`, que se usa para medir la latencia.

Para compilarlo, lee el [README principal](../../README.md).
