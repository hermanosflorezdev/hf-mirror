[English](CONTRIBUTING.md) · **Español**

# Cómo contribuir a HF Mirror

¡Gracias por querer ayudar! Esta guía es corta: léela antes de abrir un *issue* o un *pull request*.

## Antes de empezar

- **Errores:** abre un *issue* que diga cómo reproducirlo. Incluye la versión de HF Mirror, la de Windows, el modelo del teléfono y su versión de Android, y si estaba por USB o por Wi-Fi. Si la app se cerró sola, puedes adjuntar el archivo `.dmp` más reciente de `%APPDATA%\HF Mirror\fallos`. Ten en cuenta que puede contener datos de tu PC.
- **Ideas nuevas:** abre primero un *issue* para hablarlo, antes de escribir mucho código.
- **Vulnerabilidades:** no las publiques en un *issue*. Sigue [SECURITY.es.md](SECURITY.es.md).

## Reglas del proyecto

Toda contribución debe respetarlas:

1. **100 % local.** Nada de servidores, cuentas, analíticas ni telemetría. La única petición de red permitida es el `version.json` opcional de actualizaciones.
2. **Fluidez primero.** El objetivo es una latencia de 70 ms o menos y 60 fps estables. Si un cambio toca el camino del video, mide antes y después.
3. **Grabar no recodifica.** La grabación copia los paquetes H.264/H.265 tal como llegan (remux).
4. **Nada que instalar en el teléfono.** `scrcpy-server` se usa sin modificar y en la versión fija.
5. **Interfaz en español e inglés**, con textos claros y sin tecnicismos. Escribe cada texto en español dentro de `tr('…')` y agrega su versión en inglés en `app/lib/l10n/en.dart`; `test/idioma_test.dart` falla si falta alguno. Los textos nativos usan `T(L"es", L"en")`.
6. **FFmpeg siempre con enlace dinámico** y en una compilación LGPL.

## Preparar el entorno

Sigue la sección **Compilar** del [README](README.es.md):

```powershell
powershell -ExecutionPolicy Bypass -File scripts\setup.ps1
cd app
flutter pub get
flutter run -d windows
```

## Pull requests

1. Haz un *fork* y crea una rama desde `main` (`arreglo/descripcion-corta` o `funcion/descripcion-corta`).
2. Mantén el cambio pequeño y enfocado: un tema por *pull request*.
3. Antes de enviarlo:
   ```powershell
   cd app
   flutter analyze
   flutter test
   ```
   Si cambias una pantalla a propósito, actualiza sus imágenes de referencia con `flutter test --update-goldens` y revísalas.
4. Pruébalo en un teléfono real si tocas el núcleo C++, el video, la grabación, ADB o los archivos. Cuenta en la descripción qué probaste y con qué teléfono.
5. No subas binarios (`.exe`, `.dll`, `.zip`), archivos de compilación, grabaciones ni datos personales: IPs, números de serie, rutas con tu usuario o capturas con contenido de tu teléfono.
6. Si agregas una dependencia de terceros, fija su versión, agrega su SHA-256 a `scripts/setup.ps1` y su licencia a `THIRD_PARTY_NOTICES.md`.

## Estilo

- **Dart:** el de `flutter analyze` (`analysis_options.yaml`).
- **C++:** C++17 en el estilo del código que ya existe. Nada de bloqueos en el hilo del render, y cada hilo debe terminar con `join` al cerrar la sesión.
- Los comentarios explican el **porqué**, no el qué.

## Licencia de las contribuciones

Al enviar un *pull request* aceptas que tu contribución se publique bajo la [licencia Apache 2.0](LICENSE) del proyecto (sección 5 de la licencia).
