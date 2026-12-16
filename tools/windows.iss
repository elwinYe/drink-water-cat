[Setup]
AppId=elwinYe.DrinkWaterCat
AppName=喝水猫
AppVersion=1.7.6
AppPublisher=elwinYe
AppPublisherURL=https://github.com/elwinYe/drink-water-cat
DefaultDirName={localappdata}\Programs\DrinkWaterCat
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
DisableProgramGroupPage=yes
SetupIconFile=..\host\cat.ico
UninstallDisplayIcon={app}\DrinkWaterCat.exe
OutputDir=..\build
OutputBaseFilename=DrinkWaterCat-1.7.6-Windows-x64-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
[Files]
Source: "..\build\DrinkWaterCat\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
[Icons]
Name: "{userprograms}\喝水猫"; Filename: "{app}\DrinkWaterCat.exe"; WorkingDir: "{app}"
[Run]
Filename: "{app}\DrinkWaterCat.exe"; WorkingDir: "{app}"; Description: "启动喝水猫"; Flags: nowait postinstall skipifsilent
