**English** · [Español](CONTRIBUTING.es.md)

# Contributing to HF Mirror

Thanks for wanting to help! This guide is short: please read it before opening an *issue* or a *pull request*.

## Before you start

- **Bugs:** open an *issue* explaining how to reproduce it. Include the HF Mirror version, the Windows version, the phone model and its Android version, and whether it was connected over USB or Wi-Fi. If the app closed by itself, you can attach the most recent `.dmp` file from `%APPDATA%\HF Mirror\fallos`. Keep in mind that it may contain data from your PC.
- **New ideas:** open an *issue* first to discuss it, before writing a lot of code.
- **Vulnerabilities:** do not post them in an *issue*. Follow [SECURITY.md](SECURITY.md).

## Project rules

Every contribution must follow them:

1. **100% local.** No servers, accounts, analytics or telemetry. The only network request allowed is the optional update `version.json`.
2. **Smoothness first.** The target is 70 ms of latency or less and a steady 60 fps. If a change touches the video path, measure before and after.
3. **Recording does not re-encode.** Recording copies the H.264/H.265 packets exactly as they arrive (remux).
4. **Nothing to install on the phone.** `scrcpy-server` is used unmodified and at the pinned version.
5. **Interface in Spanish and English**, with clear wording and no jargon. Write each text in Spanish inside `tr('…')` and add its English version to `app/lib/l10n/en.dart`; `test/idioma_test.dart` fails if one is missing. Native texts use `T(L"es", L"en")`.
6. **FFmpeg is always dynamically linked** and uses an LGPL build.

## Setting up the environment

Follow the **Build** section of the [README](README.md):

```powershell
powershell -ExecutionPolicy Bypass -File scripts\setup.ps1
cd app
flutter pub get
flutter run -d windows
```

## Pull requests

1. Fork the repository and create a branch from `main` (`arreglo/short-description` or `funcion/short-description`).
2. Keep the change small and focused: one topic per *pull request*.
3. Before submitting it:
   ```powershell
   cd app
   flutter analyze
   flutter test
   ```
   If you intentionally change a screen, update its reference images with `flutter test --update-goldens` and review them.
4. Test it on a real phone if you touch the C++ core, video, recording, ADB or files. Say in the description what you tested and on which phone.
5. Do not commit binaries (`.exe`, `.dll`, `.zip`), build files, recordings or personal data: IP addresses, serial numbers, paths containing your username, or screenshots showing your phone's content.
6. If you add a third-party dependency, pin its version, add its SHA-256 to `scripts/setup.ps1` and its license to `THIRD_PARTY_NOTICES.md`.

## Style

- **Dart:** whatever `flutter analyze` enforces (`analysis_options.yaml`).
- **C++:** C++17, in the style of the existing code. No blocking on the render thread, and every thread must end with a `join` when the session closes.
- Comments explain **why**, not what.

## License of contributions

By submitting a *pull request* you agree that your contribution is published under the project's [Apache 2.0 License](LICENSE) (section 5 of the license).
