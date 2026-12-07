; Instalador de Kairo para Windows (Inno Setup 6, gratuito)
#define AppVer "1.1.0"
#define Src "..\app\build\windows\x64\runner\Release"

[Setup]
AppId={{6E7A1B2C-4D3F-4E8A-9C1B-A0B1C2D3E4F5}
AppName=Kairo
AppVersion={#AppVer}
AppPublisher=LUCXIFVR-DEV
AppPublisherURL=https://lucxifvr-dev.github.io
AppCopyright=© 2026 — LUCXIFVR-DEV.GITHUB.IO · ALL RIGHTS RESERVED
DefaultDirName={localappdata}\Programs\Kairo
DefaultGroupName=Kairo
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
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
Name: "autostart"; Description: "Iniciar Kairo con Windows (recomendado: el móvil lo necesita encendido)"; GroupDescription: "Inicio:"

[Files]
Source: "{#Src}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Kairo"; Filename: "{app}\kairo.exe"
Name: "{group}\Desinstalar Kairo"; Filename: "{uninstallexe}"
Name: "{userdesktop}\Kairo"; Filename: "{app}\kairo.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "Kairo"; ValueData: """{app}\kairo.exe"""; Flags: uninsdeletevalue; Tasks: autostart

[Run]
Filename: "{app}\kairo.exe"; Description: "Abrir Kairo"; Flags: nowait postinstall skipifsilent
