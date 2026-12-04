; Installateur Windows de Projet Univers (Inno Setup 6), construit en CI :
;
;   flutter build windows --release
;   iscc /DVersion=3.0.0 windows\installateur.iss
;
; Produit build\paquets\Projet_Univers-<version>-windows-setup.exe.
; Installation par utilisateur (pas de droits administrateur requis).

#ifndef Version
  #define Version "0.0.0"
#endif

[Setup]
AppId={{7E3C1A52-4B8E-4F0B-9C3A-5D2E8F61B0A7}
AppName=Projet Univers
AppVersion={#Version}
AppPublisher=Projet Univers
DefaultDirName={autopf}\Projet Univers
DefaultGroupName=Projet Univers
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
OutputDir=..\build\paquets
OutputBaseFilename=Projet_Univers-{#Version}-windows-setup
SetupIconFile=runner\resources\app_icon.ico
UninstallDisplayIcon={app}\projet_univers.exe
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "bureau"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Projet Univers"; Filename: "{app}\projet_univers.exe"
Name: "{autodesktop}\Projet Univers"; Filename: "{app}\projet_univers.exe"; Tasks: bureau

[Run]
Filename: "{app}\projet_univers.exe"; Description: "{cm:LaunchProgram,Projet Univers}"; Flags: nowait postinstall skipifsilent
