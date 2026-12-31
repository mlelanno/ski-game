; Installateur Windows de Grand Domaine, compilé par paquet.ps1 avec Inno Setup 7 (jrsoftware.org).
; Sans fenêtre : GrandDomaine-Installation.exe /VERYSILENT /DIR=D:\GrandDomaine [/ANCIEN=dossier d'une version à reprendre]
; Désinstallation sans fenêtre : unins000.exe /VERYSILENT garde la partie, /SUPPRIMERSAUVEGARDES=oui l'efface.
#define Lanceur "GrandDomaine-Lanceur.exe"

[Setup]
AppId=OpenSkiTour.GrandDomaine
AppName=Grand Domaine
AppVersion={#Version}
AppVerName=Grand Domaine {#Version}
AppPublisher=OpenSkiTour
VersionInfoVersion={#Version}
DefaultDirName={code:DossierPropose}
DirExistsWarning=no
DisableWelcomePage=no
DisableDirPage=no
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
ExtraDiskSpaceRequired=209715200
CloseApplications=no
Compression=lzma2/max
SolidCompression=yes
OutputDir={#Sortie}
OutputBaseFilename=GrandDomaine-Installation
SetupIconFile={#Icone}
UninstallDisplayIcon={app}\GrandDomaine.exe
UninstallDisplayName=Grand Domaine
WizardStyle=modern
WizardImageFile=cote.png
WizardSmallImageFile=petit.png

[Languages]
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"

[Messages]
fr.WelcomeLabel2=[name] va être installé sur ce PC, sans droits administrateur.%n%nUne version déjà installée est mise à jour et ta partie est gardée.
fr.ConfirmUninstall=Retirer %1 de ce PC ?
fr.ClickNext=Clique sur Suivant pour continuer.
fr.SelectDirDesc=Où installer [name] ?
fr.SelectDirLabel3=Choisis le disque et le dossier. Les sauvegardes et les photos y seront aussi.
fr.SelectDirBrowseLabel=Parcourir permet de choisir un autre dossier.
fr.DiskSpaceWarning=Il faut %1 Ko libres, ce disque n'en a que %2.%n%nContinuer quand même ?
fr.WizardSelectTasks=Raccourcis
fr.SelectTasksDesc=Comment veux-tu lancer le jeu ?
fr.SelectTasksLabel2=Choisis les raccourcis à créer, puis clique sur Suivant.
fr.ReadyLabel1=[name] est prêt à être installé.
fr.ReadyLabel2a=Clique sur Installer, ou sur Précédent pour changer un choix.
fr.ReadyLabel2b=Clique sur Installer.
fr.ReadyMemoTasks=Choix :
fr.InstallingLabel=[name] s'installe sur ce PC.
fr.FinishedLabelNoIcons=[name] est installé.
fr.FinishedLabel=[name] est installé. Bonne glisse.
fr.ClickFinish=Clique sur Terminer pour fermer cette fenêtre.
fr.CannotContinue=Clique sur Annuler pour fermer l'installation.
fr.ExitSetupMessage=Le jeu n'est pas encore installé.%n%nQuitter quand même ?
fr.UninstallStatusLabel=%1 est en cours de retrait.
fr.UninstalledAll=%1 est retiré de ce PC.
fr.UninstalledMost=%1 est retiré. Les fichiers que tu as gardés sont toujours dans son dossier.

[Tasks]
Name: "bureau"; Description: "Raccourci sur le bureau"
Name: "menu"; Description: "Raccourci dans le menu Démarrer"

; Le dossier disparaît à la désinstallation s'il est vide, même s'il existait avant.
[Dirs]
Name: "{app}"; Flags: uninsalwaysuninstall

[Files]
Source: "{#Jeu}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{userdesktop}\Grand Domaine"; Filename: "{app}\{#Lanceur}"; WorkingDir: "{app}"; IconFilename: "{app}\GrandDomaine.exe"; Tasks: bureau
Name: "{userprograms}\Grand Domaine"; Filename: "{app}\{#Lanceur}"; WorkingDir: "{app}"; IconFilename: "{app}\GrandDomaine.exe"; Tasks: menu

[Run]
Filename: "{app}\{#Lanceur}"; Description: "Jouer maintenant"; WorkingDir: "{app}"; Flags: postinstall nowait skipifsilent

[Code]
var
  Reprise: TInputFileWizardPage;

function CibleRaccourci(Lien: String): String;
var
  Shell: Variant;
begin
  Result := '';
  if FileExists(Lien) then
    try
      Shell := CreateOleObject('WScript.Shell');
      Result := ExtractFileDir(Shell.CreateShortcut(Lien).TargetPath);
    except
    end;
end;

function JeuDuRaccourci: String;
begin
  Result := CibleRaccourci(ExpandConstant('{userdesktop}\Grand Domaine.lnk'));
  if not FileExists(AddBackslash(Result) + 'GrandDomaine.exe') then
    Result := CibleRaccourci(ExpandConstant('{userprograms}\Grand Domaine.lnk'));
  if not FileExists(AddBackslash(Result) + 'GrandDomaine.exe') then
    Result := '';
end;

function DossierPropose(Param: String): String;
var
  Libre, Total: Int64;
begin
  Result := JeuDuRaccourci;
  if Result <> '' then exit;
  if GetSpaceOnDisk64('D:\', Libre, Total) and (Libre > 3000000000) then
    Result := 'D:\GrandDomaine'
  else
    Result := ExpandConstant('{localappdata}\GrandDomaine');
end;

function Partie(Dossier: String): String;
begin
  Result := AddBackslash(Dossier) + 'sauvegarde\sauvegarde.json';
  if (Dossier = '') or not FileExists(Result) then
    Result := '';
end;

{ Une version d'avant l'installateur, posée ailleurs : sa partie est proposée à la reprise. }
function PartieTrouvee: String;
begin
  Result := Partie(ExpandConstant('{param:ANCIEN|}'));
  if Result = '' then Result := Partie(JeuDuRaccourci);
  if Result = '' then Result := Partie('D:\GrandDomaine');
  if Result = '' then Result := Partie(ExpandConstant('{localappdata}\GrandDomaine'));
end;

procedure InitializeWizard;
begin
  Reprise := CreateInputFilePage(wpSelectDir, 'Reprendre une partie', 'As-tu déjà joué avec une autre version ?',
    'Choisis son fichier sauvegarde.json, dans le dossier « sauvegarde » de l''ancien jeu. La partie est copiée, l''original ne bouge pas.' + #13#10#13#10 + 'Laisse vide pour commencer une nouvelle partie.');
  Reprise.Add('Ancienne partie :', 'Sauvegarde (sauvegarde.json)|sauvegarde.json', '.json');
  Reprise.Values[0] := PartieTrouvee;
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := (PageID = Reprise.ID) and (Partie(WizardDirValue) <> '');
end;

function Inscriptible(Dossier: String): Boolean;
var
  Essai: String;
begin
  while not DirExists(Dossier) and (ExtractFileDir(Dossier) <> Dossier) do
    Dossier := ExtractFileDir(Dossier);
  Essai := AddBackslash(Dossier) + '.essai-grand-domaine';
  Result := SaveStringToFile(Essai, '', False);
  DeleteFile(Essai);
end;

function NextButtonClick(PageID: Integer): Boolean;
begin
  Result := True;
  if (PageID = wpSelectDir) and not Inscriptible(WizardDirValue) then begin
    SuppressibleMsgBox('Windows protège ce dossier. Choisis-en un autre, par exemple dans tes documents ou sur un autre disque.', mbError, MB_OK, IDOK);
    Result := False;
  end;
  if (PageID = Reprise.ID) and (Reprise.Values[0] <> '') and not FileExists(Reprise.Values[0]) then begin
    SuppressibleMsgBox('Ce fichier n''existe pas.', mbError, MB_OK, IDOK);
    Result := False;
  end;
end;

{ Windows interdit d'écrire dans un programme qui tourne. }
function JeuOuvert(Dossier: String): Boolean;
var
  Exe: String;
begin
  Result := False;
  Exe := AddBackslash(Dossier) + 'GrandDomaine.exe';
  if FileExists(Exe) then
    try
      TFileStream.Create(Exe, fmOpenReadWrite or fmShareExclusive).Free;
    except
      Result := True;
    end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if JeuOuvert(WizardDirValue) then
    Result := 'Grand Domaine est ouvert. Ferme le jeu, puis recommence.';
end;

procedure ReprendrePartie;
var
  De, Vers: String;
  Code: Integer;
begin
  if (Reprise.Values[0] = '') or (Partie(ExpandConstant('{app}')) <> '') then exit;
  De := ExtractFileDir(Reprise.Values[0]);
  Vers := ExpandConstant('{app}\sauvegarde');
  ForceDirectories(Vers);
  if CompareText(ExtractFileName(De), 'sauvegarde') = 0 then     { photos et vidéos comprises }
    Exec(ExpandConstant('{sys}\robocopy.exe'), '"' + De + '" "' + Vers + '" /E /XD cache /XF maj.zip /R:1 /W:1', '', SW_HIDE, ewWaitUntilTerminated, Code)
  else
    CopyFile(Reprise.Values[0], Vers + '\sauvegarde.json', True);
  if Partie(ExpandConstant('{app}')) = '' then
    SuppressibleMsgBox('L''ancienne partie n''a pas pu être copiée. Elle est toujours dans' + #13#10 + De, mbError, MB_OK, IDOK);
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Actuelle: String;
begin
  Actuelle := Partie(ExpandConstant('{app}'));
  if (CurStep = ssInstall) and (Actuelle <> '') then
    CopyFile(Actuelle, ExpandConstant('{app}\sauvegarde\sauvegarde-avant-maj.json'), False);
  if CurStep = ssPostInstall then
    ReprendrePartie;
end;

function InitializeUninstall: Boolean;
begin
  Result := not JeuOuvert(ExpandConstant('{app}'));
  if not Result then
    SuppressibleMsgBox('Grand Domaine est ouvert. Ferme le jeu, puis recommence.', mbError, MB_OK, IDOK);
end;

procedure RetirerRaccourci(Lien: String);
begin
  if CompareText(CibleRaccourci(Lien), ExpandConstant('{app}')) = 0 then
    DeleteFile(Lien);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Jeu: String;
  Lignes: TArrayOfString;
  I, Coupe: Integer;
  Effacer: Boolean;
begin
  if CurUninstallStep <> usUninstall then exit;
  Jeu := ExpandConstant('{app}\');
  Effacer := ExpandConstant('{param:SUPPRIMERSAUVEGARDES|}') = 'oui';
  if not UninstallSilent and DirExists(Jeu + 'sauvegarde') then
    Effacer := TaskDialogMsgBox('Garder tes sauvegardes, photos et vidéos ?', 'Gardées, elles restent dans' + #13#10 + Jeu + 'sauvegarde' + #13#10 + 'et une nouvelle installation les retrouvera.', mbConfirmation, MB_YESNO, ['Garder ma partie', 'Tout effacer'], 0) = IDNO;
  { Les mises à jour en jeu ont pu ajouter des fichiers que l'installateur ne connaît pas. }
  if LoadStringsFromFile(Jeu + 'empreintes.txt', Lignes) then
    for I := 0 to GetArrayLength(Lignes) - 1 do begin
      Coupe := Pos('  ', Lignes[I]);
      if Coupe > 0 then
        DeleteFile(Jeu + Copy(Lignes[I], Coupe + 2, Length(Lignes[I])));
    end;
  RetirerRaccourci(ExpandConstant('{userdesktop}\Grand Domaine.lnk'));
  RetirerRaccourci(ExpandConstant('{userprograms}\Grand Domaine.lnk'));
  if Effacer then
    DelTree(Jeu + 'sauvegarde', True, True, True)
  else
    DelTree(Jeu + 'sauvegarde\cache', True, True, True);
end;
