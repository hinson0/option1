#ifndef AppVersion
  #define AppVersion "2.2.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\dist\app"
#endif
#ifndef OutputDir
  #define OutputDir "..\dist\installer"
#endif

[Setup]
AppId={{8E9A3F6E-5A21-4B7C-9D40-2F7F6B8C1E01}
AppName=option1
AppVersion={#AppVersion}
AppVerName=option1 v{#AppVersion}
AppPublisher=option1
AppPublisherURL=https://github.com/hinson0/option1
AppSupportURL=https://github.com/hinson0/option1/releases
AppUpdatesURL=https://github.com/hinson0/option1/releases
DefaultDirName={localappdata}\Programs\option1
DefaultGroupName=option1
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=commandline
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#OutputDir}
OutputBaseFilename=option1-v{#AppVersion}-windows-x64-setup
SetupIconFile=..\assets\AppIcon.ico
UninstallDisplayIcon={app}\option1.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
AppMutex=Local\option1-windows-singleton
CloseApplications=force
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional shortcuts:"; Flags: unchecked
Name: "autostart"; Description: "Launch option1 automatically when Windows starts"; GroupDescription: "Startup:"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\option1"; Filename: "{app}\option1.exe"
Name: "{group}\Uninstall option1"; Filename: "{uninstallexe}"
Name: "{autodesktop}\option1"; Filename: "{app}\option1.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "option1"; ValueData: """{app}\option1.exe"""; Flags: uninsdeletevalue; Tasks: autostart

[Run]
Filename: "{app}\option1.exe"; Description: "Launch option1"; Flags: nowait postinstall skipifsilent
Filename: "{app}\option1.exe"; Flags: nowait skipifnotsilent
