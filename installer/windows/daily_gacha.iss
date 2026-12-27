; 每日二游 Windows 安装程序（Inno Setup 6.7.4）
; 构建：E:\engineering\.tools\innosetup\ISCC.exe installer\windows\daily_gacha.iss
; 说明：按当前用户安装（不需要管理员），默认装到 %LOCALAPPDATA%\Programs\Daily Gacha；
;       卸载只移除程序文件，不会删除 %APPDATA%\DailyGacha 里的记录。

#ifndef AppVersion
  #define AppVersion "2.0.0"
#endif

#ifndef AppBuild
  #define AppBuild "2"
#endif

#ifndef BuildDir
  #define BuildDir "..\..\app\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{BEFBDE45-3736-43F6-BE1A-BABDBF0A5961}
AppName=每日二游
AppVersion={#AppVersion}
AppVerName=每日二游 {#AppVersion}
AppPublisher=Daily Gacha
AppCopyright=Copyright (C) 2026 Daily Gacha
AppComments=离线优先的每日二游奖励提醒工具
VersionInfoVersion={#AppVersion}.{#AppBuild}
VersionInfoTextVersion={#AppVersion}
VersionInfoProductName=每日二游
VersionInfoDescription=每日二游 安装程序
VersionInfoCompany=Daily Gacha
DefaultDirName={autopf}\Daily Gacha
DefaultGroupName=每日二游
DisableDirPage=no
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
UsePreviousAppDir=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.17763
OutputDir=..\..\dist
OutputBaseFilename=DailyGacha-{#AppVersion}-win-x64-setup
SetupIconFile=..\..\app\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\daily_gacha.exe
UninstallDisplayName=每日二游
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=yes
RestartApplications=no
AllowNoIcons=yes
SetupLogging=yes

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式(&D)"; GroupDescription: "附加任务："; Flags: unchecked

[Files]
Source: "{#BuildDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\每日二游"; Filename: "{app}\daily_gacha.exe"; Comment: "每日二游 · 今天的每日奖励都领完了吗？"
Name: "{autodesktop}\每日二游"; Filename: "{app}\daily_gacha.exe"; Comment: "每日二游 · 今天的每日奖励都领完了吗？"; Tasks: desktopicon

[Run]
Filename: "{app}\daily_gacha.exe"; Description: "启动 每日二游(&L)"; Flags: nowait postinstall skipifsilent
