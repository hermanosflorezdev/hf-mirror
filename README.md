<p align="center">
  <img src="logo/hf-mirror-icono-512.png" alt="HF Mirror" width="120">
</p>

<h1 align="center">HF Mirror</h1>

<p align="center">
  View, control and record your Android phone's screen from Windows.<br>
  Over a USB cable or local Wi-Fi. Free, with no accounts and no internet needed.
</p>

<p align="center">
  <a href="https://hfmirror.hermanosflorez.com">Website</a> ·
  <a href="../../releases/latest">Download</a> ·
  <a href="LICENSE">Apache 2.0 License</a>
</p>

<p align="center">
  <b>English</b> · <a href="README.es.md">Español</a>
</p>

---

HF Mirror is a Windows app by **Hermanos Florez Dev S.A.S.** It uses the same proven approach as [scrcpy](https://github.com/Genymobile/scrcpy): a small server is pushed to the phone over ADB and removed when you disconnect. There is nothing to install on the phone; you only need to turn on USB debugging.

<p align="center">
  <img src="docs/capturas/en/conectado.png" alt="Two connected phones" width="800">
</p>

## Features

- **Live mirroring** with GPU decoding (D3D11VA). It targets 60 fps and under 70 ms of latency, and reaches 120 fps if the phone supports it.
- **Mouse and keyboard control**: taps, gestures, scroll wheel, text with accented characters, and shortcuts.
- **Buttons** for Back, Home, Recents, Volume, Rotate and Full screen. You can also turn off the phone's screen while mirroring.
- **Quality**: Smooth (720p60), Balanced (1080p60) and Maximum (native resolution, up to 120 fps).
- **Screen recording to MP4 without re-encoding**: the video is saved exactly as it arrives from the phone, so recording does not affect smoothness. Includes the phone's audio on Android 11 or later.
- **Show touches in the recording**; when you finish, the phone's setting goes back to how it was.
- **Screenshots** to PNG, also copied to the Windows clipboard.
- **Shared text clipboard** between the PC and all connected phones.
- **Files**: a dual-pane PC ↔ phone explorer with a queue, progress and speed. You can also drag files onto the phone window; `.apk` files are installed automatically.
- **Photos and videos** from the phone, ready to copy to the PC in their original quality.
- **Tools**: phone info (battery, temperature, storage), local Wi-Fi, and several phones at once, each in its own window.
- **Automatic recovery**: if something fails, the app reopens by itself and reconnects the phones.
- **100% local**: no server, no accounts, no telemetry. The only optional connection is to check for updates.

<p align="center">
  <img src="docs/capturas/en/inicio.png" alt="Home screen" width="49%">
  <img src="docs/capturas/en/portapapeles.png" alt="Shared clipboard" width="49%">
</p>
<p align="center">
  <img src="docs/capturas/en/herramientas.png" alt="Tools" width="80%">
</p>

## Requirements

| | |
|---|---|
| PC | 64-bit Windows 10 or 11, with a Direct3D 11 compatible GPU |
| Phone | Android 5.0 or later (audio: Android 11 or later) |
| On the phone | Developer options → **USB debugging** turned on |
| Connection | USB data cable, or local Wi-Fi (set up once with the cable or with the QR code on Android 11+) |

## Install

Download `HFMirror-Setup-x.y.z.exe` from [Releases](../../releases/latest) and open it. The installer does not come from the Microsoft Store and is not signed, so Windows may show "Windows protected your PC": choose **More info → Run anyway**.

## Build

### What you need

- 64-bit Windows 10 or 11.
- [Flutter](https://docs.flutter.dev/get-started/install/windows/desktop) **3.50.1**, with Windows desktop support enabled.
- Visual Studio 2022 or later, with the **Desktop development with C++** workload (MSVC and Windows SDK).
- [Inno Setup 6](https://jrsoftware.org/isinfo.php), only to create the installer: `winget install JRSoftware.InnoSetup`.

### Steps

```powershell
git clone https://github.com/hermanosflorezdev/hf-mirror.git
cd hf-mirror

# 1. Downloads pinned versions of scrcpy-server, platform-tools (adb) and FFmpeg
#    and verifies their SHA-256. They go in third_party\ (not committed to the repository).
powershell -ExecutionPolicy Bypass -File scripts\setup.ps1

# 2. Run the app
cd app
flutter pub get
flutter run -d windows

# 3. Tests
flutter test
```

To create the installer, from the repository root:

```powershell
powershell -ExecutionPolicy Bypass -File installer\crear.ps1 -Notas "- Change 1"
```

The installer and `version.json` are written to `installer\salida\`. Debug symbols (`.pdb`) are written to `installer\simbolos\<version>\`; they are not shipped, but they are needed to read the crash dumps the app saves in `%APPDATA%\HF Mirror\fallos`.

The pinned versions and their SHA-256 hashes are listed in [`third_party/VERSIONES.md`](third_party/VERSIONES.md).

### Structure

```
app/                 Flutter UI (Windows)
native/hf_core/      C++ plugin: ADB, scrcpy protocol, FFmpeg (D3D11VA), phone windows, recording
  reloj/             Source of the small .dex that measures latency (third_party/reloj/hf-reloj.dex)
scripts/setup.ps1    Downloads the third-party dependencies
installer/           Inno Setup (hfmirror.iss) and packaging script (crear.ps1)
diseno/  logo/       Reference design and branding
landing/             Static website (hfmirror.hermanosflorez.com)
```

## Contributing

Contributions are welcome, in English or Spanish. Read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request. To report a vulnerability, follow [SECURITY.md](SECURITY.md) and do not open a public issue.

Maintained by Hernan Florez ([@hernanflorezs](https://github.com/hernanflorezs)).

## License

HF Mirror is distributed under the [Apache 2.0 License](LICENSE). © 2026 Hermanos Florez Dev S.A.S.

It uses third-party software (scrcpy, FFmpeg, Android platform-tools, and the Inter and Space Grotesk fonts); their licenses and credits are in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). "Android" is a trademark of Google LLC. HF Mirror is not affiliated with Google or Genymobile.
