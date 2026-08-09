#ifndef MyAppVersion
#define MyAppVersion "1.0.0"
#endif

#define MyAppName "PowerShell IT Support Toolkit"
#define MyAppPublisher "itsjoxdev"
#define MyAppExeName "IT-Toolkit.exe"

[Setup]
; AppId uniquely identifies this application. Do not change it in future releases!
AppId={{5F9D2F3C-09B8-4A1E-B7C6-348D20349DF1}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DisableProgramGroupPage=yes
PrivilegesRequired=admin
OutputDir=release
OutputBaseFilename=PowerShell-IT-Support-Toolkit-Setup
SetupIconFile=build\IT-Toolkit.ico
UninstallDisplayIcon={app}\IT-Toolkit.ico
Compression=lzma
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "build\Application\{#MyAppExeName}"; DestDir: "{app}"; Flags: ignoreversion
Source: "build\Application\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
Source: "build\IT-Toolkit.ico"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\IT-Toolkit.ico"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; IconFilename: "{app}\IT-Toolkit.ico"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(MyAppName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
