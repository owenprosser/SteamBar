; SteamBar Agent installer (Inno Setup 6).
; Built by .github/workflows/agent-release.yml:
;   ISCC /DAppVersion=1.2.3 /DSourceDir=<publish folder> /O<output folder> SteamBarAgent.iss
;
; Per-user install into %LOCALAPPDATA%\Programs\SteamBarAgent, no admin needed. The optional firewall
; task asks for admin once. The agent's tray menu runs this installer silently with /RELAUNCH to update.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\SteamBarAgent\bin\Release\net10.0-windows\win-x64\publish"
#endif

#define AppName "SteamBar Agent"
#define AppExe "SteamBarAgent.exe"
#define RunKey "Software\Microsoft\Windows\CurrentVersion\Run"
#define RunValue "SteamBarAgent"
#define FirewallRule "SteamBar Agent"

[Setup]
; Never change AppId: upgrades and the agent's update check (Platform/Installation.cs) rely on it.
AppId={{2C0A02F3-3AB0-480F-B713-4E156A814C72}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher=SteamBar
AppPublisherURL=https://github.com/owenprosser/SteamBar
VersionInfoVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\SteamBarAgent
DisableDirPage=yes
DisableProgramGroupPage=yes
DisableReadyPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
; The agent is stopped in PrepareToInstall instead (see [Code]).
CloseApplications=no
OutputBaseFilename=SteamBarAgentSetup-{#AppVersion}
SetupIconFile=..\SteamBarAgent\AppIcon.ico
UninstallDisplayIcon={app}\{#AppExe}
UninstallDisplayName={#AppName}
WizardStyle=modern
Compression=lzma2/max
SolidCompression=yes

[Tasks]
Name: "startatlogin"; Description: "Start {#AppName} when I sign in"
Name: "firewall"; Description: "Let the Mac connect through Windows Firewall on private networks (asks for administrator permission)"

[Files]
Source: "{#SourceDir}\{#AppExe}"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\{#AppName}"; Filename: "{app}\{#AppExe}"

[Registry]
; Not on silent updates: the tray's Start at Login item owns this value after the first install.
Root: HKCU; Subkey: "{#RunKey}"; ValueType: string; ValueName: "{#RunValue}"; \
  ValueData: """{app}\{#AppExe}"""; Tasks: startatlogin; Check: IsInteractive

[Run]
Filename: "{app}\{#AppExe}"; Description: "Start {#AppName} now"; Flags: nowait postinstall skipifsilent
; Silent update from the tray menu.
Filename: "{app}\{#AppExe}"; Flags: nowait; Check: ShouldRelaunch

[Code]
function IsInteractive: Boolean;
begin
  Result := not WizardSilent;
end;

function ShouldRelaunch: Boolean;
begin
  Result := Pos('/RELAUNCH', UpperCase(GetCmdTail)) > 0;
end;

{ Stops a running agent so its exe can be replaced or removed. When the agent started this
  update itself it is already quitting, so give it a moment to shut its server down cleanly. }
procedure StopAgent;
var
  ResultCode: Integer;
begin
  if ShouldRelaunch then
    Sleep(3000);
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM {#AppExe}', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  if ResultCode = 0 then
    Sleep(500);
end;

function FirewallRuleExists: Boolean;
var
  ResultCode: Integer;
begin
  Result := Exec(ExpandConstant('{sys}\netsh.exe'), 'advfirewall firewall show rule name="{#FirewallRule}"',
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode) and (ResultCode = 0);
end;

{ One elevated cmd replaces any earlier copy of the rule with one for this exe. }
procedure AddFirewallRule;
var
  ResultCode: Integer;
  Params: String;
begin
  Params := '/C netsh advfirewall firewall delete rule name="{#FirewallRule}" >nul 2>&1 & ' +
    'netsh advfirewall firewall add rule name="{#FirewallRule}" dir=in action=allow enable=yes profile=private ' +
    'program="' + ExpandConstant('{app}\{#AppExe}') + '"';
  if not ShellExec('runas', ExpandConstant('{cmd}'), Params, '', SW_HIDE, ewWaitUntilTerminated, ResultCode)
    or (ResultCode <> 0) then
    MsgBox('The Windows Firewall rule wasn''t added. When Windows asks whether to allow SteamBar Agent, ' +
      'tick Private networks and click Allow.', mbInformation, MB_OK);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  StopAgent;
  Result := '';
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if (CurStep = ssPostInstall) and WizardIsTaskSelected('firewall') and IsInteractive then
    AddFirewallRule;
end;

function InitializeUninstall: Boolean;
begin
  StopAgent;
  Result := True;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ResultCode: Integer;
begin
  if CurUninstallStep <> usPostUninstall then
    Exit;
  RegDeleteValue(HKCU, '{#RunKey}', '{#RunValue}');
  if FirewallRuleExists then
    ShellExec('runas', ExpandConstant('{sys}\netsh.exe'), 'advfirewall firewall delete rule name="{#FirewallRule}"',
      '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  if not UninstallSilent and (MsgBox('Also delete SteamBar Agent''s settings, including the token that pairs it with the Mac?',
    mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES) then
    DelTree(ExpandConstant('{userappdata}\SteamBarAgent'), True, True, True);
end;
