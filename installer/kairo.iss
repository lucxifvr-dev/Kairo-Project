; Instalador de Kairo para Windows (Inno Setup 6, gratuito)
#define AppVer "1.2.0"
#define Src "..\app\build\windows\x64\runner\Release"

[Setup]
AppId={{6E7A1B2C-4D3F-4E8A-9C1B-A0B1C2D3E4F5}
AppName=Kairo
AppVersion={#AppVer}
AppPublisher=LUCXIFVR-DEV
AppPublisherURL=https://lucxifvr-dev.github.io
AppCopyright=© 2026 — LUCXIFVR-DEV.GITHUB.IO · ALL RIGHTS RESERVED
; Program Files: el guardián corre como servicio del sistema y su carpeta no debe poder modificarla un usuario normal.
DefaultDirName={autopf}\Kairo
UsePreviousAppDir=no
DefaultGroupName=Kairo
DisableProgramGroupPage=yes
PrivilegesRequired=admin
OutputDir=..\dist
OutputBaseFilename=Kairo-Setup-{#AppVer}
SetupIconFile=..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\kairo.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
CloseApplications=yes

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "Crear acceso directo en el escritorio"; GroupDescription: "Accesos:"
Name: "autostart"; Description: "Iniciar Kairo con Windows en la bandeja (recomendado: el móvil lo necesita)"; GroupDescription: "Inicio:"
Name: "guard"; Description: "Instalar el Guardián: servicio ligero (unos 4 MB) para abrir Kairo y apagar la PC desde el móvil aunque Kairo esté cerrado"; GroupDescription: "Inicio:"

[InstallDelete]
; Las versiones anteriores se instalaban en la carpeta del usuario: se retiran.
Type: filesandordirs; Name: "{localappdata}\Programs\Kairo"

[Files]
Source: "{#Src}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "..\guard\KairoGuard.exe"; DestDir: "{app}"; Flags: ignoreversion; Tasks: guard

[Icons]
Name: "{group}\Kairo"; Filename: "{app}\kairo.exe"
Name: "{group}\Desinstalar Kairo"; Filename: "{uninstallexe}"
Name: "{userdesktop}\Kairo"; Filename: "{app}\kairo.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Kairo"; ValueData: """{app}\kairo.exe"" --minimized"; Flags: uninsdeletevalue; Tasks: autostart

[Run]
; Cortafuegos: Kairo (TCP 8765) solo desde Tailscale; Guardián (UDP 8767) solo desde la red local y Tailscale.
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Kairo"""; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Kairo"" dir=in action=allow program=""{app}\kairo.exe"" protocol=TCP localport=8765 remoteip=100.64.0.0/10 profile=any"; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Kairo Guardian"""; Flags: runhidden; Tasks: guard
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Kairo Guardian"" dir=in action=allow program=""{app}\KairoGuard.exe"" protocol=UDP localport=8767 remoteip=LocalSubnet,100.64.0.0/10 profile=any"; Flags: runhidden; Tasks: guard
Filename: "{sys}\sc.exe"; Parameters: "create KairoGuard binPath= ""\""{app}\KairoGuard.exe\"""" start= auto DisplayName= ""Kairo Guardian"""; Flags: runhidden; Tasks: guard
Filename: "{sys}\sc.exe"; Parameters: "description KairoGuard ""Mantiene Tailscale activo y permite abrir Kairo o apagar la PC desde el movil vinculado."""; Flags: runhidden; Tasks: guard
Filename: "{sys}\sc.exe"; Parameters: "failure KairoGuard reset= 86400 actions= restart/5000/restart/5000/restart/60000"; Flags: runhidden; Tasks: guard
Filename: "{sys}\sc.exe"; Parameters: "start KairoGuard"; Flags: runhidden; Tasks: guard
Filename: "{app}\kairo.exe"; Description: "Abrir Kairo"; Flags: nowait postinstall skipifsilent runasoriginaluser
; Actualización automática desde Kairo (instalación silenciosa): se vuelve a abrir solo.
Filename: "{app}\kairo.exe"; Flags: nowait runasoriginaluser; Check: WizardSilent

[UninstallRun]
Filename: "{sys}\sc.exe"; Parameters: "stop KairoGuard"; Flags: runhidden; RunOnceId: "StopGuard"
Filename: "{sys}\sc.exe"; Parameters: "delete KairoGuard"; Flags: runhidden; RunOnceId: "DelGuard"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Kairo Guardian"""; Flags: runhidden; RunOnceId: "FwGuard"
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Kairo"""; Flags: runhidden; RunOnceId: "FwKairo"

[Code]
// Antes de copiar archivos: detener el guardián (si ya existía) para poder reemplazarlo.
function PrepareToInstall(var NeedsRestart: Boolean): String;
var R: Integer;
begin
  Exec(ExpandConstant('{sys}\sc.exe'), 'stop KairoGuard', '', SW_HIDE, ewWaitUntilTerminated, R);
  Sleep(1500);
  Result := '';
end;
