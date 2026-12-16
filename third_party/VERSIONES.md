# Versiones fijas

| Pieza | Versión | SHA-256 del paquete descargado |
|---|---|---|
| scrcpy (cliente oficial, solo referencia) | 5.0.1 | b12a2c4ee8be317422451fc7dcf8ee20a71b5ea7ef9ad73ddd825a25316227a5 |
| scrcpy-server | 5.0.1 | 764eb6f79811d5211fe9df341120882ba9994c7a61b897d7bf3fb662e53bc536 |
| scrcpy (código fuente, referencia) | 5.0.1 | 79cd9d6eaf874f41cbff081014ddc15a4e4a3e156c7b338dd199b3bcb701302d |
| platform-tools | 37.0.3 | 89d108360a3bf2924d3bea837239edaccc22fd6ff5befd3787c4348a9fe4f09d |
| FFmpeg win64 LGPL shared (BtbN, 2026-12-03) | 8.1.4 | 9b5b520180e6b356a4b8d56ec350fb48d6bb648caaedc5a156dfdbba8a0b5f1f |

Compilado con Flutter 3.50.1, Visual Studio 2026 (18.11.2), MSVC 14.51 y Windows SDK 10.0.26100.
`scripts/setup.ps1` descarga scrcpy-server, platform-tools y FFmpeg y verifica estos SHA-256. FFmpeg es la compilación `autobuild-2026-12-03-12-48` de BtbN; como BtbN borra sus compilaciones diarias, se sirve una copia idéntica desde el release `dependencias` del repositorio. El cliente oficial y el código de scrcpy fueron solo referencia y no se descargan.
