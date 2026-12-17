; Instalador de HF Mirror. Se compila con installer\crear.ps1 (pasa Version y Origen).
#ifndef Version
  #define Version "1.0.0"
#endif
#ifndef Origen
  #define Origen "..\app\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{6B0E6A0D-3C57-4B8E-9C0B-7A1F2D4E5A90}
AppName=HF Mirror
AppVersion={#Version}
AppPublisher=Hermanos Florez Dev S.A.S.
AppPublisherURL=https://hermanosflorez.com
VersionInfoVersion={#Version}
DefaultDirName={autopf}\HF Mirror
DefaultGroupName=HF Mirror
DisableProgramGroupPage=yes
DisableDirPage=yes
; Por usuario: instalar y actualizar no pide permisos de administrador.
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=salida
OutputBaseFilename=HFMirror-Setup-{#Version}
SetupIconFile=..\logo\hf-mirror.ico
UninstallDisplayIcon={app}\hf_mirror.exe
UninstallDisplayName=HF Mirror
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
; Español si Windows está en español; inglés en cualquier otro idioma.
ShowLanguageDialog=no
CloseApplications=no
RestartApplications=no

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[CustomMessages]
en.Escritorio=Create a desktop shortcut
es.Escritorio=Crear un acceso directo en el escritorio
en.Abrir=Open HF Mirror
es.Abrir=Abrir HF Mirror
en.BorrarAjustes=Also delete your settings? Recordings and screenshots are not deleted.
es.BorrarAjustes=¿Borrar también tus ajustes? Las grabaciones y capturas no se borran.

[Tasks]
Name: "escritorio"; Description: "{cm:Escritorio}"

[InstallDelete]
; Restos de versiones anteriores que ya no se usan.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#Origen}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "licencias\*"; DestDir: "{app}\licencias"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\HF Mirror"; Filename: "{app}\hf_mirror.exe"
Name: "{autodesktop}\HF Mirror"; Filename: "{app}\hf_mirror.exe"; Tasks: escritorio

[Run]
Filename: "{app}\hf_mirror.exe"; Description: "{cm:Abrir}"; Flags: nowait postinstall skipifsilent
; Al actualizar desde la app, se vuelve a abrir sola.
Filename: "{app}\hf_mirror.exe"; Flags: nowait; Check: WizardSilent

[UninstallDelete]
Type: dirifempty; Name: "{app}"

[Code]
// Cierra los procesos que se ejecutan desde nuestra carpeta: la app y su adb. No toca otros adb.
function CerrarDe(Carpeta: String; Solo: String; Matar: Boolean): Integer;
var
  Wmi, Lista, P: Variant;
  I: Integer;
  Ruta: String;
begin
  Result := 0;
  try
    Wmi := CreateOleObject('WbemScripting.SWbemLocator');
    Wmi := Wmi.ConnectServer('.', 'root\cimv2');
    Lista := Wmi.ExecQuery('SELECT ProcessId, ExecutablePath FROM Win32_Process WHERE Name = "' + Solo + '"');
    for I := 0 to Lista.Count - 1 do
    begin
      P := Lista.ItemIndex(I);
      if not VarIsNull(P.ExecutablePath) then
      begin
        Ruta := P.ExecutablePath;
        if CompareText(Ruta, AddBackslash(Carpeta) + Solo) = 0 then
        begin
          Result := Result + 1;
          if Matar then P.Terminate();
        end;
      end;
    end;
  except
    Log('WMI: ' + GetExceptionMessage);
  end;
end;

// Pide a la app que cierre bien (restaura el teléfono). Si no lo hace en 15 s, la cierra.
procedure CerrarTodo(Carpeta: String);
var
  I: Integer;
  H: HWND;
begin
  H := FindWindowByClassName('HFCoreMsg');
  if (H <> 0) and (CerrarDe(Carpeta, 'hf_mirror.exe', False) > 0) then
    PostMessage(H, RegisterWindowMessage('HFMirrorSalir'), 0, 0);
  for I := 1 to 30 do
  begin
    if CerrarDe(Carpeta, 'hf_mirror.exe', False) = 0 then Break;
    Sleep(500);
  end;
  CerrarDe(Carpeta, 'hf_mirror.exe', True);
  CerrarDe(Carpeta, 'adb.exe', True);
  Sleep(700);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  CerrarTodo(ExpandConstant('{app}'));
  Result := '';
end;

procedure CurUninstallStepChanged(Paso: TUninstallStep);
begin
  if Paso = usUninstall then
  begin
    CerrarTodo(ExpandConstant('{app}'));
    RegDeleteValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Run', 'HF Mirror');
    if not UninstallSilent then
      if MsgBox(CustomMessage('BorrarAjustes'), mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        DelTree(ExpandConstant('{userappdata}\HF Mirror'), True, True, True);
  end;
end;
