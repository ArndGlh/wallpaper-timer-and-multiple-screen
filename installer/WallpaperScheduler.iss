; Wallpaper Scheduler - Inno Setup Installer
; - Install per-user (no admin required)
; - Configure per-monitor schedules during installation
; - Copy selected images into the application folder
; - Generate config/monitor-*.json and config/settings.json
; - Register/unregister the scheduled task silently

#define AppName "Wallpaper Scheduler"
#define AppVersion "1.0.0"
#define AppPublisher "ArndGlh"

[Setup]
AppId={{9A4D1B0E-6A13-4F6C-9D9D-8F4A54B0D42E}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher={#AppPublisher}
DefaultDirName={localappdata}\WallpaperScheduler
DisableDirPage=no
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir=..
OutputBaseFilename=WallpaperScheduler-Setup
Compression=lzma
SolidCompression=yes
WizardStyle=modern

; No Start Menu shortcuts: we intentionally omit [Icons]

[Files]
; --- Core project files ---
; NOTE: Adjust Source paths to match your repository layout when compiling the installer.
Source: "..\config\*";   DestDir: "{app}\config";  Flags: recursesubdirs createallsubdirs ignoreversion
Source: "..\scripts\*";  DestDir: "{app}\scripts"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "..\README.md";  DestDir: "{app}";         Flags: ignoreversion
Source: "..\LICENSE";    DestDir: "{app}";         Flags: ignoreversion

[Run]
; Register the scheduled task after install (silent)
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; \
  Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\scripts\Install-Task.ps1"""; \
  Flags: runhidden waituntilterminated

[UninstallRun]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; \
  Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\scripts\Uninstall-Task.ps1"""; \
  Flags: runhidden waituntilterminated; \
  RunOnceId: "WallpaperScheduler_UninstallTask"

[Code]
const
  SM_CMONITORS = 80;

type
  TMonitorPage = record
    Page: TWizardPage;
    List: TNewListBox;
    BtnAdd: TNewButton;
    BtnRemove: TNewButton;
    BtnBrowse: TNewButton;
    EdStart: TNewEdit;
    EdEnd: TNewEdit;
    EdImage: TNewEdit;
    LblHint: TNewStaticText;
  end;

var
  MonitorCount: Integer;
  MonitorPages: array of TMonitorPage;

function ReplaceAll(const s, search, repl: string): string;
var
  tmp: string;
  p: Integer;
begin
  tmp := s;
  p := Pos(search, tmp);
  while p > 0 do begin
    Delete(tmp, p, Length(search));
    Insert(repl, tmp, p);
    p := Pos(search, tmp);
  end;
  Result := tmp;
end;

function LastDotPos(const s: string): Integer;
var
  i: Integer;
begin
  Result := 0;
  for i := Length(s) downto 1 do begin
    if s[i] = '.' then begin
      Result := i;
      exit;
    end;
  end;
end;

function GetSystemMetrics(nIndex: Integer): Integer;
  external 'GetSystemMetrics@user32.dll stdcall';

function Pad2(n: Integer): string;
begin
  if n < 10 then Result := '0' + IntToStr(n) else Result := IntToStr(n);
end;

function DefaultStartForRow(row: Integer): string;
var
  hour: Integer;
begin
  { Order requested: 01..23 then 00 (last row) }
  if row = 23 then hour := 0 else hour := row + 1;
  Result := Pad2(hour) + ':00';
end;

function DefaultEndForRow(row: Integer): string;
var
  hour: Integer;
begin
  if row = 23 then hour := 0 else hour := row + 1;
  Result := Pad2(hour) + ':59';
end;

function IsTwoDigits(const s: string): Boolean;
begin
  Result :=
    (Length(s) = 2) and
    (s[1] >= '0') and (s[1] <= '9') and
    (s[2] >= '0') and (s[2] <= '9');
end;

function IsValidHHMM(const s: string): Boolean;
var
  h, m: Integer;
  sh, sm: string;
begin
  { Validate strict "HH:mm" with 00-23 / 00-59 }
  Result := False;

  if Length(s) <> 5 then exit;
  if s[3] <> ':' then exit;

  sh := Copy(s, 1, 2);
  sm := Copy(s, 4, 2);

  if (not IsTwoDigits(sh)) or (not IsTwoDigits(sm)) then exit;

  h := StrToInt(sh);
  m := StrToInt(sm);

  if (h < 0) or (h > 23) then exit;
  if (m < 0) or (m > 59) then exit;

  Result := True;
end;

function BuildRowText(const sStart, sEnd, sImg: string): string;
begin
  Result := sStart + ' -> ' + sEnd + ' | ' + sImg;
end;

procedure ParseRowText(const row: string; var sStart, sEnd, sImg: string);
var
  pArrow, pPipe: Integer;
begin
  sStart := '';
  sEnd := '';
  sImg := '';

  pArrow := Pos(' -> ', row);
  pPipe  := Pos(' | ', row);

  if (pArrow = 0) or (pPipe = 0) then exit;

  sStart := Copy(row, 1, pArrow - 1);
  sEnd   := Copy(row, pArrow + 4, pPipe - (pArrow + 4));
  sImg   := Copy(row, pPipe + 3, Length(row) - (pPipe + 3) + 1);
end;

procedure UpdateEditorFromSelection(m: Integer);
var
  idx: Integer;
  sStart, sEnd, sImg: string;
begin
  idx := MonitorPages[m].List.ItemIndex;
  if idx < 0 then exit;

  ParseRowText(MonitorPages[m].List.Items[idx], sStart, sEnd, sImg);

  MonitorPages[m].EdStart.Text := sStart;
  MonitorPages[m].EdEnd.Text   := sEnd;
  MonitorPages[m].EdImage.Text := sImg;
end;

procedure ApplyEditsToSelected(m: Integer);
var
  idx: Integer;
begin
  idx := MonitorPages[m].List.ItemIndex;
  if idx < 0 then exit;

  MonitorPages[m].List.Items[idx] :=
    BuildRowText(MonitorPages[m].EdStart.Text, MonitorPages[m].EdEnd.Text, MonitorPages[m].EdImage.Text);
end;

procedure OnListClick(Sender: TObject);
var
  m: Integer;
begin
  for m := 0 to GetArrayLength(MonitorPages)-1 do begin
    if Sender = MonitorPages[m].List then begin
      UpdateEditorFromSelection(m);
      exit;
    end;
  end;
end;

procedure OnEditorChange(Sender: TObject);
var
  m: Integer;
begin
  for m := 0 to GetArrayLength(MonitorPages)-1 do begin
    if (Sender = MonitorPages[m].EdStart) or (Sender = MonitorPages[m].EdEnd) or (Sender = MonitorPages[m].EdImage) then begin
      ApplyEditsToSelected(m);
      exit;
    end;
  end;
end;

procedure AddDefaultRows(m: Integer);
var
  i: Integer;
begin
  for i := 0 to 23 do begin
    MonitorPages[m].List.Items.Add(BuildRowText(DefaultStartForRow(i), DefaultEndForRow(i), ''));
  end;
end;

procedure OnAddClick(Sender: TObject);
var
  m: Integer;
  rowIndex: Integer;
begin
  for m := 0 to GetArrayLength(MonitorPages)-1 do begin
    if Sender = MonitorPages[m].BtnAdd then begin
      if MonitorPages[m].List.Items.Count >= 24 then begin
        MsgBox('Maximum 24 rows per monitor.', mbInformation, MB_OK);
        exit;
      end;

      rowIndex := MonitorPages[m].List.Items.Count;
      MonitorPages[m].List.Items.Add(
        BuildRowText(DefaultStartForRow(rowIndex), DefaultEndForRow(rowIndex), '')
      );

      MonitorPages[m].List.ItemIndex := MonitorPages[m].List.Items.Count - 1;
      UpdateEditorFromSelection(m);
      exit;
    end;
  end;
end;

procedure OnRemoveClick(Sender: TObject);
var
  m: Integer;
  idx: Integer;
begin
  for m := 0 to GetArrayLength(MonitorPages)-1 do begin
    if Sender = MonitorPages[m].BtnRemove then begin
      if MonitorPages[m].List.Items.Count <= 1 then begin
        MsgBox('Minimum 1 row per monitor.', mbInformation, MB_OK);
        exit;
      end;

      idx := MonitorPages[m].List.ItemIndex;
      if idx < 0 then begin
        MsgBox('Select a row to remove.', mbInformation, MB_OK);
        exit;
      end;

      MonitorPages[m].List.Items.Delete(idx);

      if idx >= MonitorPages[m].List.Items.Count then
        idx := MonitorPages[m].List.Items.Count - 1;

      MonitorPages[m].List.ItemIndex := idx;
      UpdateEditorFromSelection(m);
      exit;
    end;
  end;
end;

procedure OnBrowseClick(Sender: TObject);
var
  m: Integer;
  filename: string;
begin
  for m := 0 to GetArrayLength(MonitorPages)-1 do begin
    if Sender = MonitorPages[m].BtnBrowse then begin
      if MonitorPages[m].List.ItemIndex < 0 then begin
        MsgBox('Select a row first.', mbInformation, MB_OK);
        exit;
      end;

      filename := '';
      if GetOpenFileName('Select an image', filename,
        'Image files|*.png;*.jpg;*.jpeg;*.bmp;*.webp|All files|*.*',
        '', '') then
      begin
        MonitorPages[m].EdImage.Text := filename;
        ApplyEditsToSelected(m);
      end;

      exit;
    end;
  end;
end;

procedure InitializeWizard();
var
  i: Integer;
  p: TWizardPage;
  yTop: Integer;
begin
  MonitorCount := GetSystemMetrics(SM_CMONITORS);
  if MonitorCount < 1 then MonitorCount := 1;

  SetArrayLength(MonitorPages, MonitorCount);

  for i := 0 to MonitorCount - 1 do begin
    p := CreateCustomPage(wpSelectDir,
      'Monitor ' + IntToStr(i) + ' schedule',
      'Configure time ranges and wallpapers for monitor index ' + IntToStr(i) + '.');

    MonitorPages[i].Page := p;

    yTop := 0;

    MonitorPages[i].LblHint := TNewStaticText.Create(p);
    MonitorPages[i].LblHint.Parent := p.Surface;
    MonitorPages[i].LblHint.Left := ScaleX(0);
    MonitorPages[i].LblHint.Top := ScaleY(yTop);
    MonitorPages[i].LblHint.Width := p.SurfaceWidth;
    MonitorPages[i].LblHint.Caption :=
      'Rows: 1..24. Default is 24 hourly rows (01:00-01:59 ... 23:00-23:59, then 00:00-00:59).'#13#10 +
      'Select a row to edit. Choose an image file per row.';

    yTop := yTop + 40;

    MonitorPages[i].List := TNewListBox.Create(p);
    MonitorPages[i].List.Parent := p.Surface;
    MonitorPages[i].List.Left := ScaleX(0);
    MonitorPages[i].List.Top := ScaleY(yTop);
    MonitorPages[i].List.Width := p.SurfaceWidth;
    MonitorPages[i].List.Height := ScaleY(200);
    MonitorPages[i].List.OnClick := @OnListClick;

    AddDefaultRows(i);

    yTop := yTop + 210;

    MonitorPages[i].BtnAdd := TNewButton.Create(p);
    MonitorPages[i].BtnAdd.Parent := p.Surface;
    MonitorPages[i].BtnAdd.Left := ScaleX(0);
    MonitorPages[i].BtnAdd.Top := ScaleY(yTop);
    MonitorPages[i].BtnAdd.Width := ScaleX(100);
    MonitorPages[i].BtnAdd.Caption := 'Add row';
    MonitorPages[i].BtnAdd.OnClick := @OnAddClick;

    MonitorPages[i].BtnRemove := TNewButton.Create(p);
    MonitorPages[i].BtnRemove.Parent := p.Surface;
    MonitorPages[i].BtnRemove.Left := ScaleX(110);
    MonitorPages[i].BtnRemove.Top := ScaleY(yTop);
    MonitorPages[i].BtnRemove.Width := ScaleX(100);
    MonitorPages[i].BtnRemove.Caption := 'Remove row';
    MonitorPages[i].BtnRemove.OnClick := @OnRemoveClick;

    yTop := yTop + 35;

    MonitorPages[i].EdStart := TNewEdit.Create(p);
    MonitorPages[i].EdStart.Parent := p.Surface;
    MonitorPages[i].EdStart.Left := ScaleX(0);
    MonitorPages[i].EdStart.Top := ScaleY(yTop);
    MonitorPages[i].EdStart.Width := ScaleX(80);
    MonitorPages[i].EdStart.OnChange := @OnEditorChange;

    MonitorPages[i].EdEnd := TNewEdit.Create(p);
    MonitorPages[i].EdEnd.Parent := p.Surface;
    MonitorPages[i].EdEnd.Left := ScaleX(90);
    MonitorPages[i].EdEnd.Top := ScaleY(yTop);
    MonitorPages[i].EdEnd.Width := ScaleX(80);
    MonitorPages[i].EdEnd.OnChange := @OnEditorChange;

    MonitorPages[i].EdImage := TNewEdit.Create(p);
    MonitorPages[i].EdImage.Parent := p.Surface;
    MonitorPages[i].EdImage.Left := ScaleX(180);
    MonitorPages[i].EdImage.Top := ScaleY(yTop);
    MonitorPages[i].EdImage.Width := ScaleX(p.SurfaceWidth - 280);
    MonitorPages[i].EdImage.OnChange := @OnEditorChange;

    MonitorPages[i].BtnBrowse := TNewButton.Create(p);
    MonitorPages[i].BtnBrowse.Parent := p.Surface;
    MonitorPages[i].BtnBrowse.Left := ScaleX(p.SurfaceWidth - 90);
    MonitorPages[i].BtnBrowse.Top := ScaleY(yTop);
    MonitorPages[i].BtnBrowse.Width := ScaleX(90);
    MonitorPages[i].BtnBrowse.Caption := 'Browse...';
    MonitorPages[i].BtnBrowse.OnClick := @OnBrowseClick;

    MonitorPages[i].List.ItemIndex := 0;
    UpdateEditorFromSelection(i);
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  m, r: Integer;
  rowText: string;
  sStart, sEnd, sImg: string;
begin
  Result := True;

  for m := 0 to GetArrayLength(MonitorPages) - 1 do begin
    if CurPageID = MonitorPages[m].Page.ID then begin

      if MonitorPages[m].List.Items.Count < 1 then begin
        MsgBox('You must keep at least 1 row for monitor ' + IntToStr(m) + '.', mbError, MB_OK);
        Result := False;
        exit;
      end;

      for r := 0 to MonitorPages[m].List.Items.Count - 1 do begin
        rowText := MonitorPages[m].List.Items[r];
        ParseRowText(rowText, sStart, sEnd, sImg);

        if (not IsValidHHMM(sStart)) or (not IsValidHHMM(sEnd)) then begin
          MsgBox('Invalid time format on monitor ' + IntToStr(m) +
            ', row ' + IntToStr(r+1) + '. Use HH:mm (24h).', mbError, MB_OK);
          Result := False;
          exit;
        end;

        if (sImg = '') then begin
          MsgBox('Missing image on monitor ' + IntToStr(m) +
            ', row ' + IntToStr(r+1) + '.', mbError, MB_OK);
          Result := False;
          exit;
        end;

        if not FileExists(sImg) then begin
          MsgBox('Image file not found on monitor ' + IntToStr(m) +
            ', row ' + IntToStr(r+1) + ':'#13#10 + sImg, mbError, MB_OK);
          Result := False;
          exit;
        end;
      end;
    end;
  end;
end;

function SanitizeFileName(const s: string): string;
var
  i: Integer;
  c: Char;
begin
  Result := '';
  for i := 1 to Length(s) do begin
    c := s[i];
    if (c >= 'a') and (c <= 'z') then Result := Result + c
    else if (c >= 'A') and (c <= 'Z') then Result := Result + c
    else if (c >= '0') and (c <= '9') then Result := Result + c
    else if (c = '.') or (c = '-') or (c = '_') then Result := Result + c
    else Result := Result + '_';
  end;
end;

function GetExt(const path: string): string;
var
  p: Integer;
begin
  p := LastDotPos(path);
  if p > 0 then
    Result := Copy(path, p, Length(path) - p + 1)
  else
    Result := '.png';
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  m, r: Integer;
  rowText: string;
  sStart, sEnd, sImg: string;
  destDir, destFile, relPath, jsonPath, settingsPath: string;
  json, settings: string;
begin
  if CurStep = ssPostInstall then begin
    { Generate configs and copy images after files are installed }

    settings :=
      '{'#13#10 +
      '  "InstalledAt": "' + GetDateTimeString('yyyy-mm-dd"T"hh:nn:ss', #0, #0) + '",'#13#10 +
      '  "MonitorCount": ' + IntToStr(MonitorCount) + ','#13#10 +
      '  "Configs": ['#13#10;

    for m := 0 to GetArrayLength(MonitorPages) - 1 do begin
      json :=
        '{'#13#10 +
        '  "MonitorIndex": ' + IntToStr(m) + ','#13#10 +
        '  "Schedule": ['#13#10;

      destDir := ExpandConstant('{app}\images\monitor-' + IntToStr(m+1));
      ForceDirectories(destDir);

      for r := 0 to MonitorPages[m].List.Items.Count - 1 do begin
        rowText := MonitorPages[m].List.Items[r];
        ParseRowText(rowText, sStart, sEnd, sImg);

        destFile := 'wallpaper_' + ReplaceAll(sStart, ':', '') + '_' + ReplaceAll(sEnd, ':', '') + GetExt(sImg);
        destFile := SanitizeFileName(destFile);

        CopyFile(sImg, destDir + '\' + destFile, False);

        relPath := 'images/monitor-' + IntToStr(m+1) + '/' + destFile;

        json := json + '    { "Start": "' + sStart + '", "End": "' + sEnd + '", "Image": "' + relPath + '" }';
        if r < MonitorPages[m].List.Items.Count - 1 then json := json + ',';
        json := json + #13#10;
      end;

      json := json + '  ]'#13#10 + '}'#13#10;

      jsonPath := ExpandConstant('{app}\config\monitor-' + IntToStr(m+1) + '.json');
      SaveStringToFile(jsonPath, json, False);

      settings := settings + '    { "MonitorIndex": ' + IntToStr(m) +
        ', "ConfigFile": "config/monitor-' + IntToStr(m+1) + '.json" }';
      if m < GetArrayLength(MonitorPages) - 1 then settings := settings + ',';
      settings := settings + #13#10;
    end;

    settings :=
      settings +
      '  ]'#13#10 +
      '}'#13#10;

    settingsPath := ExpandConstant('{app}\config\settings.json');
    SaveStringToFile(settingsPath, settings, False);
  end;
end;
