; Installateur Windows (Inno Setup 6), compilé par .github/workflows/windows.yml :
;   ISCC.exe /DAppVersion=1.0.0 windows\installer\poker_local.iss
; à lancer après « flutter build windows --release ».

#ifndef AppVersion
  #define AppVersion "1.0.0"
#endif

[Setup]
AppId={{6C0E7C1B-0E0B-4C52-9B57-5B0F6B2D7E41}
AppName=Poker Local
AppVersion={#AppVersion}
AppPublisher=Poker Local
DefaultDirName={autopf}\Poker Local
DisableProgramGroupPage=yes
DisableDirPage=yes
; Administrateur : nécessaire pour la règle du pare-feu ci-dessous.
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\poker_local.exe
OutputDir=..\..\build\dist
OutputBaseFilename=poker-local-installation
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "bureau"; Description: "{cm:CreateDesktopIcon}"

[InstallDelete]
; Une mise à jour ne garde pas d'anciens fichiers.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{autoprograms}\Poker Local"; Filename: "{app}\poker_local.exe"
Name: "{autodesktop}\Poker Local"; Filename: "{app}\poker_local.exe"; Tasks: bureau

[Run]
; Les téléphones doivent pouvoir joindre une table hébergée sur ce PC, même
; si Windows classe le Wi-Fi de la maison en « réseau public ». Limité à cette
; appli et aux appareils du réseau local.
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Poker Local"""; Flags: runhidden
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall add rule name=""Poker Local"" dir=in action=allow protocol=TCP program=""{app}\poker_local.exe"" remoteip=localsubnet profile=any"; Flags: runhidden
Filename: "{app}\poker_local.exe"; Description: "{cm:LaunchProgram,Poker Local}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""Poker Local"""; Flags: runhidden; RunOnceId: "PareFeu"
