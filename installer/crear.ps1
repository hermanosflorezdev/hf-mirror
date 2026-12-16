# Compila la app, crea el instalador y el version.json para publicar.
# Uso: powershell -ExecutionPolicy Bypass -File installer\crear.ps1 -Notas "- Cambio 1`n- Cambio 2"
param([string]$Notas = '- Primera versión', [switch]$Obligatoria, [string]$Version)
$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot
$prueba = [bool]$Version
if (-not $Version) { $Version = [regex]::Match((Get-Content "$raiz\app\pubspec.yaml" -Raw), '(?m)^version:\s*([\d.]+)').Groups[1].Value }

Push-Location "$raiz\app"
try {
  $extra = @(); if ($prueba) { $extra = @("--build-name=$Version") }
  & flutter build windows --release @extra
  if ($LASTEXITCODE) { throw 'No compiló la app' }
} finally { Pop-Location }

# Carpeta limpia: la de compilación puede tener restos.
$sal = "$PSScriptRoot\salida"; $tmp = "$sal\app"
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
New-Item -ItemType Directory -Force $tmp | Out-Null
$rel = "$raiz\app\build\windows\x64\runner\Release"
$archivos = 'hf_mirror.exe', 'hf_core_plugin.dll', 'cnativeapi.dll', 'flutter_windows.dll', 'adb.exe', 'AdbWinApi.dll', 'AdbWinUsbApi.dll',
  'avcodec-62.dll', 'avformat-62.dll', 'avutil-60.dll', 'swresample-6.dll', 'scrcpy-server', 'hf-reloj.dex'
$archivos | ForEach-Object { Copy-Item "$rel\$_" $tmp }
Copy-Item "$rel\data" $tmp -Recurse

# Simbolos de esta version: no se entregan. Sirven para leer los archivos de fallo
# que la app guarda en %APPDATA%\HF Mirror\fallos.
$sim = "$PSScriptRoot\simbolos\$Version"; New-Item -ItemType Directory -Force $sim | Out-Null
Get-ChildItem "$raiz\app\build\windows\x64" -Recurse -Include hf_mirror.pdb, hf_core_plugin.pdb |
  Where-Object FullName -match '\\Release\\' | Copy-Item -Destination $sim
'hf_mirror.exe', 'hf_core_plugin.dll' | ForEach-Object { Copy-Item "$rel\$_" $sim }

# Biblioteca de Visual C++: en el PC del cliente puede faltar.
$vs = & "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath
$crt = Get-ChildItem "$vs\VC\Redist\MSVC\*\x64\Microsoft.VC*.CRT" -Directory | Sort-Object FullName | Select-Object -Last 1
'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll' | ForEach-Object { Copy-Item "$($crt.FullName)\$_" $tmp }

# Licencias, también como archivos.
$lic = "$PSScriptRoot\licencias"; New-Item -ItemType Directory -Force $lic | Out-Null
Copy-Item "$raiz\app\assets\licencias\*.txt" $lic
Copy-Item "$raiz\app\assets\fonts\*-OFL.txt" $lic

$iscc = @("$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe", "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Falta Inno Setup 6: winget install JRSoftware.InnoSetup' }
& $iscc /Q "/DVersion=$Version" "/DOrigen=$tmp" "$PSScriptRoot\hfmirror.iss"
if ($LASTEXITCODE) { throw 'No se creó el instalador' }

$exe = "$sal\HFMirror-Setup-$Version.exe"
$json = [ordered]@{
  version = $Version
  url = "https://hermanosflorez.com/hfmirror/HFMirror-Setup-$Version.exe"
  sha256 = (Get-FileHash $exe -Algorithm SHA256).Hash.ToLower()
  obligatoria = [bool]$Obligatoria
  notas = $Notas
} | ConvertTo-Json
[IO.File]::WriteAllText("$sal\version.json", $json, (New-Object Text.UTF8Encoding $false))
Remove-Item $tmp -Recurse -Force
"Listo: $exe ($([math]::Round((Get-Item $exe).Length / 1MB)) MB)"
"Sube a https://hermanosflorez.com/hfmirror/ primero el instalador y después version.json"
