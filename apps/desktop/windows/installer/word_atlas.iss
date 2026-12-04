; 词光 · Word Atlas Plus — Windows 安装包脚本（Inno Setup 6）
;
; 由 CI 调用（仓库根目录执行）：
;   ISCC.exe /DAppVersion=1.0.0 ^
;            /DSourceDir=<绝对路径>\apps\desktop\build\windows\x64\runner\Release ^
;            /DOutputDir=<绝对路径>\dist ^
;            /DLangFile="C:\Program Files (x86)\Inno Setup 6\Languages\ChineseSimplified.isl" ^
;            apps\desktop\windows\installer\word_atlas.iss
;
; 约定的三条产品要求：
;   1. 安装向导默认中文 —— [Languages] 只有简体中文，且 ShowLanguageDialog=no
;   2. 可更改安装目录 —— 不设置 DisableDirPage，保留「选择安装位置」
;   3. 默认创建桌面快捷方式 —— [Tasks] 的 desktopicon 用 checkedonce

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\..\dist"
#endif
#ifndef LangFile
  ; 同目录携带官方第三方简体中文词条（Inno Setup 6.x 发行包不自带中文），
  ; 与 runner 上的 Inno 版本解耦；CI 会传绝对路径覆盖。
  #define LangFile "ChineseSimplified.isl"
#endif

#define AppFullName "词光 · Word Atlas Plus"
#define AppExeName "word_atlas_desktop.exe"
#define AppPublisher "Word Atlas"

[Setup]
; AppId 一旦随正式版发布就不能再改：改了会被当成另一个应用重复安装，
; 旧版本也不会出现在「应用和功能」的升级路径里。
AppId={{8F3C5A92-2B4E-4F6B-9C1D-7A5E3B2D4C81}
AppName={#AppFullName}
AppVersion={#AppVersion}
AppVerName={#AppFullName} {#AppVersion}
AppPublisher={#AppPublisher}
AppSupportURL=https://github.com/skeyboy/word-atlas-plus
; 默认装到 Program Files；非管理员用户可在提权对话框里改为「仅为我安装」，
; 那时 {autopf} 自动落到 %LOCALAPPDATA%\Programs。
DefaultDirName={autopf}\Word Atlas Plus
; 显式保留目录选择页：用户能改安装目录（这是需求之一）。
DisableDirPage=no
DefaultGroupName={#AppFullName}
AllowNoIcons=yes
OutputDir={#OutputDir}
OutputBaseFilename=word-atlas-windows-{#AppVersion}-setup
; 用应用自身图标做安装包与卸载项图标。
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#AppExeName}
UninstallDisplayName={#AppFullName}
Compression=lzma2/ultra64
SolidCompression=yes
WizardStyle=modern
; Flutter Windows 桌面端只有 runner/x64 产物；x64compatible 同时覆盖 x64 与 ARM64 上的 x64 仿真
; （Inno Setup 6.3+ 支持该标识，项目要求 >= 6.5 以自带中文语言文件）。
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
PrivilegesRequiredOverridesAllowed=dialog
; 固定中文向导：ShowLanguageDialog=no 时使用 [Languages] 的第一项。
ShowLanguageDialog=no
; 覆盖安装时若应用在运行，先关闭再替换文件，避免写入被占用。
CloseApplications=yes
RestartApplications=no
; 不在卸载时删除 {app} 下的用户数据：进度与设置写在 %APPDATA%，
; 与安装目录无关，默认卸载行为已足够干净。

[Languages]
; 简体中文词条来自 Inno Setup 自带的 ChineseSimplified.isl；
; 若该文件缺失，CI 会传 /DLangFile=compiler:Default.isl 回退为英文向导并给出 warning。
Name: "chinesesimplified"; MessagesFile: "{#LangFile}"

[Tasks]
; checkedonce = 默认勾选，用户可自行取消。
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce

[Files]
; Flutter 产物是一个目录：exe + DLL + data\，整目录递归安装。
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{#AppFullName}"; Filename: "{app}\{#AppExeName}"
Name: "{autodesktop}\{#AppFullName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#StringChange(AppFullName, '&', '&&')}}"; Flags: nowait postinstall skipifsilent
