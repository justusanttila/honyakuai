; The Windows installer (Inno Setup 6), made by the build workflow from a
; release build:
;
;   flutter build windows --release --build-name=0.1.0 --build-number=42
;   iscc /DVersion=0.1.0 /DBuild=42 ^
;        /DSetup=HonyakuAI-0.1.0-42-windows-x64-setup ^
;        installer\windows\honyakuai.iss
;
; It installs for the current user only, so it asks for no administrator
; rights, and a newer one installs over the last: the AppId below stays
; the same for good. Uninstalling keeps the user's books, glossaries and
; translations, which live in their own folders, not the app's.

#ifndef Version
  #define Version "0.0.0"
#endif
#ifndef Build
  #define Build "0"
#endif
; The installer's file name is "Setup", not "File": the preprocessor has a
; "file" directive, and {#File} reads as that, with its argument missing.
#ifndef Setup
  #define Setup "HonyakuAI-setup"
#endif
#define Release "..\..\build\windows\x64\runner\Release"

[Setup]
AppId={{FB5C5239-E360-470F-B612-07016833A456}
AppName=HonyakuAI
AppVersion={#Version}
AppVerName=HonyakuAI {#Version}
AppPublisher=Justus Anttila
VersionInfoVersion={#Version}.{#Build}
DefaultDirName={autopf}\HonyakuAI
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
; A running HonyakuAI is asked to close before its files are replaced.
CloseApplications=yes
WizardStyle=modern
SetupIconFile=..\..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\honyakuai.exe
OutputDir=..\..\build\windows\installer
OutputBaseFilename={#Setup}
Compression=lzma2
SolidCompression=yes

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; The last version's assets, so none it dropped are left behind.
Type: filesandordirs; Name: "{app}\data"

[Files]
Source: "{#Release}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\HonyakuAI"; Filename: "{app}\honyakuai.exe"
Name: "{autodesktop}\HonyakuAI"; Filename: "{app}\honyakuai.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\honyakuai.exe"; Description: "{cm:LaunchProgram,HonyakuAI}"; Flags: nowait postinstall skipifsilent
; The in-app update runs this setup with /SILENT /RELAUNCH=1 and the app
; quits; this starts it again once the new files are in.
Filename: "{app}\honyakuai.exe"; Flags: nowait skipifnotsilent; Check: RelaunchAfterUpdate

[Code]
function RelaunchAfterUpdate: Boolean;
begin
  Result := ExpandConstant('{param:RELAUNCH|0}') = '1';
end;

// Setup's check boxes lose their left edge at 150% display scaling: Inno
// Setup reserves room for a box of the old fixed 13-pixel size but draws it
// at the scaled size. Growing the gap by what scaling adds fits it again.
procedure FitCheckBoxes(List: TNewCheckListBox);
begin
  List.Offset := ScaleX(4) + ScaleX(13) - 13;
end;

procedure InitializeWizard;
begin
  FitCheckBoxes(WizardForm.TasksList);
  FitCheckBoxes(WizardForm.RunList);
end;

// Over an earlier HonyakuAI, Setup is an update: it keeps the folder and the
// desktop shortcut choice from last time and goes straight to Update.
function IsUpdate: Boolean;
begin
  Result := WizardForm.PrevAppDir <> '';
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := (PageID = wpSelectTasks) and IsUpdate;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID = wpReady) and IsUpdate then begin
    WizardForm.PageNameLabel.Caption := 'Ready to Update';
    WizardForm.PageDescriptionLabel.Caption :=
      'Setup is now ready to update HonyakuAI on your computer.';
    WizardForm.ReadyLabel.Caption :=
      'Click Update to continue with the update.';
    WizardForm.NextButton.Caption := '&Update';
  end;
end;
