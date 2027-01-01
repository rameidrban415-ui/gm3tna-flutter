[Setup]
AppId={{360DF711-BB9D-4F4B-88AF-9E38A1628BD1}
AppName=GM3TNA
AppVersion=6.59.87
AppPublisher=GM3TNA
AppPublisherURL=https://gm3tnachat.devs.surf/
AppSupportURL=https://gm3tnachat.devs.surf/
DefaultDirName={localappdata}\Programs\GM3TNA
DefaultGroupName=GM3TNA
PrivilegesRequired=lowest
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
UninstallDisplayIcon={app}\rooh_voice.exe
SetupIconFile=..\windows\runner\resources\app_icon.ico
OutputDir=..\dist
OutputBaseFilename=GM3TNA-Windows-6.59.87-Setup-x64
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
DisableProgramGroupPage=yes

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{userprograms}\GM3TNA"; Filename: "{app}\rooh_voice.exe"; WorkingDir: "{app}"
Name: "{userdesktop}\GM3TNA"; Filename: "{app}\rooh_voice.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\rooh_voice.exe"; Description: "Launch GM3TNA"; Flags: nowait postinstall skipifsilent
