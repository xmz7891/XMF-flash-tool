; Inno Setup script for XMF Flash Tool (portable full build -> installer).
; Build: ISCC.exe /Qp installer\XMF.iss

#define MyAppName "XMF Flash Tool"
#define MyAppVersion "0.7.2"
#define MyAppPublisher "XMF"
#define MyAppExeName "XMF.exe"
#define MySourceDir "..\dist\XMF-Flash-Tool-full"

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "ChineseSimplified.isl"

[Setup]
AppId={{B7E4C2A1-5D3F-4A88-9C1E-7F2B6D8A0C34}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppSupportURL=https://github.com/
DefaultDirName={autopf}\XMF Flash Tool
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
; Per-user install by default (no admin prompt); the user can still choose another dir.
PrivilegesRequired=lowest
OutputDir=..\dist\installer
OutputBaseFilename=XMF-Flash-Tool-Setup-{#MyAppVersion}
SetupIconFile=..\resources\xmf.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ShowLanguageDialog=auto
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
LicenseFile=LICENSE.txt
CloseApplications=yes
RestartApplications=no
VersionInfoVersion=0.7.2.0
VersionInfoCompany={#MyAppPublisher}
VersionInfoDescription=XMF Flash Tool 安装程序
VersionInfoProductName={#MyAppName}
VersionInfoProductVersion={#MyAppVersion}

[CustomMessages]
english.AdditionalIcons=Additional icons:
english.CreateDesktopIcon=Create a desktop shortcut
english.UninstallProgram=Uninstall %1
english.LaunchProgram=Launch %1
chinesesimplified.AdditionalIcons=附加快捷方式：
chinesesimplified.CreateDesktopIcon=创建桌面快捷方式
chinesesimplified.UninstallProgram=卸载 %1
chinesesimplified.LaunchProgram=立即运行 %1

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#MySourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#MyAppName}}"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: files; Name: "{app}\*.log"
