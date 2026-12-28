; Installer for BP PDF. Per user, so it needs no administrator rights.
;   ISCC /DAppVersion=1.1.0 packaging\windows\bp_pdf.iss
#ifndef AppVersion
  #error Pass /DAppVersion=x.y.z
#endif

[Setup]
; Never change AppId: it is what makes a new version replace the old one.
AppId={{7C0E3B52-5B0B-4E0C-9C39-1D6B0A5C2F41}
AppName=BP PDF
AppVersion={#AppVersion}
AppPublisher=bpstack
AppPublisherURL=https://github.com/bpstack/bp_pdf
DefaultDirName={autopf}\BP PDF
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\..\LICENSE
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\bp_pdf.exe
OutputDir=..\..\dist
OutputBaseFilename=bp_pdf-v{#AppVersion}-windows-x64-setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
ChangesAssociations=yes

[Languages]
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[InstallDelete]
; Files a previous version had and this one may not.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "..\..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Registry]
; Offers the app in "Open with" for PDFs, without becoming the default.
Root: HKA; Subkey: "Software\Classes\bpstack.bp_pdf"; ValueType: string; ValueData: "PDF"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\bpstack.bp_pdf\Application"; ValueType: string; ValueName: "ApplicationName"; ValueData: "BP PDF"
Root: HKA; Subkey: "Software\Classes\bpstack.bp_pdf\DefaultIcon"; ValueType: string; ValueData: "{app}\bp_pdf.exe,0"
Root: HKA; Subkey: "Software\Classes\bpstack.bp_pdf\shell\open\command"; ValueType: string; ValueData: """{app}\bp_pdf.exe"" ""%1"""
Root: HKA; Subkey: "Software\Classes\.pdf\OpenWithProgids"; ValueType: string; ValueName: "bpstack.bp_pdf"; ValueData: ""; Flags: uninsdeletevalue

[Icons]
Name: "{autoprograms}\BP PDF"; Filename: "{app}\bp_pdf.exe"
Name: "{autodesktop}\BP PDF"; Filename: "{app}\bp_pdf.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\bp_pdf.exe"; Description: "{cm:LaunchProgram,BP PDF}"; Flags: nowait postinstall skipifsilent
