# Descarga las dependencias de terceros en versiones fijas y verifica su SHA-256.
# Uso: powershell -ExecutionPolicy Bypass -File scripts\setup.ps1 [-Forzar]
#
# Deja todo en third_party\, donde lo espera native\hf_core\windows\CMakeLists.txt:
#   third_party\scrcpy-server\scrcpy-server-v5.0.1
#   third_party\platform-tools\platform-tools\adb.exe ...
#   third_party\ffmpeg\ffmpeg-n8.1.4-win64-lgpl-shared-8.1\{bin,include,lib}
# Los paquetes quedan guardados en third_party\_descargas\ para no bajarlos otra vez.
param([switch]$Forzar)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$raiz = Split-Path $PSScriptRoot
$tp = Join-Path $raiz 'third_party'
$cache = Join-Path $tp '_descargas'
New-Item -ItemType Directory -Force $cache | Out-Null

# Cada pieza: archivo, SHA-256, direcciones (se prueban en orden) y donde queda.
# FFmpeg: es la compilacion de BtbN/FFmpeg-Builds "autobuild-2026-12-03-12-48"
# (ffmpeg-n8.1.4-win64-lgpl-shared-8.1). BtbN borra sus compilaciones diarias, asi que
# se sirve una copia identica (mismo SHA-256) desde el release "dependencias" de este
# repositorio. Codigo fuente: https://github.com/FFmpeg/FFmpeg/tree/n8.1.4
$piezas = @(
  @{
    nombre = 'scrcpy-server 5.0.1 (Apache-2.0)'
    archivo = 'scrcpy-server-v5.0.1'
    sha256 = '764eb6f79811d5211fe9df341120882ba9994c7a61b897d7bf3fb662e53bc536'
    urls = @('https://github.com/Genymobile/scrcpy/releases/download/v5.0.1/scrcpy-server-v5.0.1')
    destino = 'scrcpy-server'
    prueba = 'scrcpy-server\scrcpy-server-v5.0.1'
  },
  @{
    nombre = 'Android SDK Platform-Tools 37.0.3'
    archivo = 'platform-tools_r37.0.3-win.zip'
    sha256 = '89d108360a3bf2924d3bea837239edaccc22fd6ff5befd3787c4348a9fe4f09d'
    urls = @('https://dl.google.com/android/repository/platform-tools_r37.0.3-win.zip')
    destino = 'platform-tools'
    prueba = 'platform-tools\platform-tools\adb.exe'
  },
  @{
    nombre = 'FFmpeg 8.1.4 win64 LGPL shared (BtbN)'
    archivo = 'ffmpeg-n8.1.4-win64-lgpl-shared-8.1.zip'
    sha256 = '9b5b520180e6b356a4b8d56ec350fb48d6bb648caaedc5a156dfdbba8a0b5f1f'
    urls = @('https://github.com/hermanosflorezdev/hf-mirror/releases/download/dependencias/ffmpeg-n8.1.4-win64-lgpl-shared-8.1.zip')
    destino = 'ffmpeg'
    prueba = 'ffmpeg\ffmpeg-n8.1.4-win64-lgpl-shared-8.1\lib\avcodec.lib'
  }
)

function Get-Hash([string]$ruta) { (Get-FileHash $ruta -Algorithm SHA256).Hash.ToLower() }

foreach ($p in $piezas) {
  $listo = Join-Path $tp $p.prueba
  if ((Test-Path $listo) -and -not $Forzar) { "Ya esta: $($p.nombre)"; continue }

  $paquete = Join-Path $cache $p.archivo
  if ((Test-Path $paquete) -and (Get-Hash $paquete) -ne $p.sha256) { Remove-Item $paquete -Force }
  if (-not (Test-Path $paquete)) {
    $ok = $false
    foreach ($url in $p.urls) {
      "Descargando $($p.nombre)`n  $url"
      try {
        Invoke-WebRequest -Uri $url -OutFile "$paquete.parcial" -UseBasicParsing
        Move-Item "$paquete.parcial" $paquete -Force
        $ok = $true; break
      } catch {
        "  No se pudo: $($_.Exception.Message)"
        Remove-Item "$paquete.parcial" -Force -ErrorAction SilentlyContinue
      }
    }
    if (-not $ok) { throw "No se pudo descargar $($p.archivo)" }
  }

  $hash = Get-Hash $paquete
  if ($hash -ne $p.sha256) {
    Remove-Item $paquete -Force
    throw "SHA-256 no coincide para $($p.archivo)`n  esperado: $($p.sha256)`n  obtenido: $hash"
  }
  "  SHA-256 correcto"

  $dest = Join-Path $tp $p.destino
  if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
  New-Item -ItemType Directory -Force $dest | Out-Null
  if ($p.archivo -like '*.zip') { Expand-Archive $paquete -DestinationPath $dest -Force }
  else { Copy-Item $paquete $dest }
  if (-not (Test-Path $listo)) { throw "Falta $listo despues de preparar $($p.nombre)" }
  "  Listo en third_party\$($p.destino)"
}

$dex = Join-Path $tp 'reloj\hf-reloj.dex'
if (-not (Test-Path $dex)) { throw "Falta $dex (viene en el repositorio)" }
'Dependencias listas.'
