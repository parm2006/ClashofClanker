#ifndef AppVersion
  #define AppVersion "0.0.0-dev"
#endif
#ifndef AppFileVersion
  #define AppFileVersion "3.0.1.0"
#endif
#ifndef StageDir
  #define StageDir "..\dist\ClashOfClanker"
#endif
#ifndef OutDir
  #define OutDir "..\dist"
#endif

[Setup]
AppId={{8D7E4A6F-5B2B-4E1C-9B42-7C8F6A2E19B4}
AppName=Clash of Clanker
AppVersion={#AppVersion}
AppPublisher=parm2006
AppPublisherURL=https://parm2006.github.io/ClashofClanker/
AppSupportURL=https://github.com/parm2006/ClashofClanker/issues
VersionInfoVersion={#AppFileVersion}
VersionInfoCompany=parm2006
VersionInfoDescription=Clash of Clanker Windows Installer
VersionInfoProductName=Clash of Clanker
VersionInfoProductVersion={#AppVersion}
VersionInfoCopyright=Copyright (C) parm2006 (GNU GPL v3)
DefaultDirName={localappdata}\ClashOfClanker
DefaultGroupName=Clash of Clanker
PrivilegesRequired=lowest
DisableProgramGroupPage=yes
OutputDir={#OutDir}
OutputBaseFilename=ClashOfClanker-Setup
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
LicenseFile={#StageDir}\LICENSE

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
; Keep any existing user config.ini untouched on upgrade!
Source: "{#StageDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Clash of Clanker"; Filename: "{app}\ClashOfClanker.exe"
Name: "{autodesktop}\Clash of Clanker"; Filename: "{app}\ClashOfClanker.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\ClashOfClanker.exe"; Description: "{cm:LaunchProgram,Clash of Clanker}"; Flags: nowait postinstall skipifsilent
