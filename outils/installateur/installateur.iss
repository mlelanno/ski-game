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
; La langue de Windows, sinon la première de la liste.
ShowLanguageDialog=no
WizardImageFile=cote.png
WizardSmallImageFile=petit.png

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "de"; MessagesFile: "compiler:Languages\German.isl"
Name: "it"; MessagesFile: "compiler:Languages\Italian.isl"
Name: "ru"; MessagesFile: "compiler:Languages\Russian.isl"
Name: "zh"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[LangOptions]
zh.DialogFontName=Microsoft YaHei UI
zh.WelcomeFontName=Microsoft YaHei UI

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

[CustomMessages]
fr.Bureau=Raccourci sur le bureau
fr.Demarrer=Raccourci dans le menu Démarrer
fr.Jouer=Jouer maintenant
fr.Reprise=Reprendre une partie
fr.RepriseQuestion=As-tu déjà joué avec une autre version ?
fr.RepriseAide=Choisis son fichier sauvegarde.json, dans le dossier « sauvegarde » de l'ancien jeu. La partie est copiée, l'original ne bouge pas.%n%nLaisse vide pour commencer une nouvelle partie.
fr.Ancienne=Ancienne partie :
fr.Filtre=Sauvegarde
fr.Protege=Windows protège ce dossier. Choisis-en un autre, par exemple dans tes documents ou sur un autre disque.
fr.Absent=Ce fichier n'existe pas.
fr.Ouvert=Grand Domaine est ouvert. Ferme le jeu, puis recommence.
fr.CopieRatee=L'ancienne partie n'a pas pu être copiée. Elle est toujours dans
fr.Garder=Garder tes sauvegardes, photos et vidéos ?
fr.Gardees=Gardées, elles restent dans%n%1%net une nouvelle installation les retrouvera.
fr.GarderOui=Garder ma partie
fr.GarderNon=Tout effacer

en.Bureau=Desktop shortcut
en.Demarrer=Start menu shortcut
en.Jouer=Play now
en.Reprise=Continue a saved game
en.RepriseQuestion=Have you played another version before?
en.RepriseAide=Choose its sauvegarde.json file, in the "sauvegarde" folder of the old game. Your game is copied, the original stays where it is.%n%nLeave empty to start a new game.
en.Ancienne=Old saved game:
en.Filtre=Saved game
en.Protege=Windows protects this folder. Choose another one, for example in your documents or on another drive.
en.Absent=This file does not exist.
en.Ouvert=Grand Domaine is running. Close the game, then try again.
en.CopieRatee=The old saved game could not be copied. It is still in
en.Garder=Keep your saved games, photos and videos?
en.Gardees=If kept, they stay in%n%1%nand a new installation will find them.
en.GarderOui=Keep my game
en.GarderNon=Delete everything

es.Bureau=Acceso directo en el escritorio
es.Demarrer=Acceso directo en el menú Inicio
es.Jouer=Jugar ahora
es.Reprise=Continuar una partida
es.RepriseQuestion=¿Ya has jugado con otra versión?
es.RepriseAide=Elige su archivo sauvegarde.json, en la carpeta «sauvegarde» del juego anterior. La partida se copia y el original no se toca.%n%nDéjalo vacío para empezar una partida nueva.
es.Ancienne=Partida anterior:
es.Filtre=Partida guardada
es.Protege=Windows protege esta carpeta. Elige otra, por ejemplo en tus documentos o en otro disco.
es.Absent=Este archivo no existe.
es.Ouvert=Grand Domaine está abierto. Cierra el juego y vuelve a intentarlo.
es.CopieRatee=No se pudo copiar la partida anterior. Sigue en
es.Garder=¿Conservar tus partidas, fotos y vídeos?
es.Gardees=Si los conservas, se quedan en%n%1%ny una nueva instalación los encontrará.
es.GarderOui=Conservar mi partida
es.GarderNon=Borrar todo

de.Bureau=Verknüpfung auf dem Desktop
de.Demarrer=Verknüpfung im Startmenü
de.Jouer=Jetzt spielen
de.Reprise=Spielstand übernehmen
de.RepriseQuestion=Hast du schon eine andere Version gespielt?
de.RepriseAide=Wähle die Datei sauvegarde.json im Ordner „sauvegarde“ des alten Spiels. Der Spielstand wird kopiert, das Original bleibt erhalten.%n%nLeer lassen, um neu zu beginnen.
de.Ancienne=Alter Spielstand:
de.Filtre=Spielstand
de.Protege=Windows schützt diesen Ordner. Wähle einen anderen, zum Beispiel in deinen Dokumenten oder auf einem anderen Laufwerk.
de.Absent=Diese Datei gibt es nicht.
de.Ouvert=Grand Domaine läuft noch. Schließe das Spiel und versuche es noch einmal.
de.CopieRatee=Der alte Spielstand konnte nicht kopiert werden. Er liegt weiterhin in
de.Garder=Spielstände, Fotos und Videos behalten?
de.Gardees=Sie bleiben dann in%n%1%nund werden bei einer neuen Installation wiedergefunden.
de.GarderOui=Spielstand behalten
de.GarderNon=Alles löschen

it.Bureau=Collegamento sul desktop
it.Demarrer=Collegamento nel menu Start
it.Jouer=Gioca ora
it.Reprise=Riprendi una partita
it.RepriseQuestion=Hai già giocato con un'altra versione?
it.RepriseAide=Scegli il file sauvegarde.json nella cartella «sauvegarde» del vecchio gioco. La partita viene copiata, l'originale non si tocca.%n%nLascia vuoto per iniziare una nuova partita.
it.Ancienne=Vecchia partita:
it.Filtre=Salvataggio
it.Protege=Windows protegge questa cartella. Scegline un'altra, per esempio nei tuoi documenti o su un altro disco.
it.Absent=Questo file non esiste.
it.Ouvert=Grand Domaine è aperto. Chiudi il gioco e riprova.
it.CopieRatee=Non è stato possibile copiare la vecchia partita. Si trova ancora in
it.Garder=Conservare partite, foto e video?
it.Gardees=Se conservati, restano in%n%1%ne una nuova installazione li ritroverà.
it.GarderOui=Conserva la partita
it.GarderNon=Cancella tutto

ru.Bureau=Ярлык на рабочем столе
ru.Demarrer=Ярлык в меню «Пуск»
ru.Jouer=Играть сейчас
ru.Reprise=Перенести сохранение
ru.RepriseQuestion=Ты уже играл в другую версию?
ru.RepriseAide=Выбери файл sauvegarde.json в папке «sauvegarde» старой игры. Сохранение копируется, оригинал остаётся на месте.%n%nОставь поле пустым, чтобы начать новую игру.
ru.Ancienne=Старое сохранение:
ru.Filtre=Сохранение
ru.Protege=Windows защищает эту папку. Выбери другую, например в документах или на другом диске.
ru.Absent=Такого файла нет.
ru.Ouvert=Grand Domaine запущен. Закрой игру и повтори попытку.
ru.CopieRatee=Не удалось скопировать старое сохранение. Оно по-прежнему в папке
ru.Garder=Оставить сохранения, фото и видео?
ru.Gardees=Они останутся в папке%n%1%nи новая установка их найдёт.
ru.GarderOui=Сохранить
ru.GarderNon=Удалить всё

zh.Bureau=桌面快捷方式
zh.Demarrer=开始菜单快捷方式
zh.Jouer=立即开始游戏
zh.Reprise=继承存档
zh.RepriseQuestion=你玩过其他版本吗？
zh.RepriseAide=请选择旧版游戏“sauvegarde”文件夹中的 sauvegarde.json 文件。存档会被复制，原文件不变。%n%n留空则开始新游戏。
zh.Ancienne=旧存档：
zh.Filtre=存档
zh.Protege=此文件夹受 Windows 保护。请选择其他文件夹，例如“文档”或其他磁盘。
zh.Absent=该文件不存在。
zh.Ouvert=Grand Domaine 正在运行。请关闭游戏后重试。
zh.CopieRatee=旧存档无法复制，仍保存在
zh.Garder=保留你的存档、照片和视频吗？
zh.Gardees=保留后，它们会留在%n%1%n重新安装时可继续使用。
zh.GarderOui=保留存档
zh.GarderNon=全部删除

[Tasks]
Name: "bureau"; Description: "{cm:Bureau}"
Name: "menu"; Description: "{cm:Demarrer}"

; Le dossier disparaît à la désinstallation s'il est vide, même s'il existait avant.
[Dirs]
Name: "{app}"; Flags: uninsalwaysuninstall

[Files]
Source: "{#Jeu}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{userdesktop}\Grand Domaine"; Filename: "{app}\{#Lanceur}"; WorkingDir: "{app}"; IconFilename: "{app}\GrandDomaine.exe"; Tasks: bureau
Name: "{userprograms}\Grand Domaine"; Filename: "{app}\{#Lanceur}"; WorkingDir: "{app}"; IconFilename: "{app}\GrandDomaine.exe"; Tasks: menu

[Run]
Filename: "{app}\{#Lanceur}"; Description: "{cm:Jouer}"; WorkingDir: "{app}"; Flags: postinstall nowait skipifsilent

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
  Reprise := CreateInputFilePage(wpSelectDir, CustomMessage('Reprise'), CustomMessage('RepriseQuestion'), CustomMessage('RepriseAide'));
  Reprise.Add(CustomMessage('Ancienne'), CustomMessage('Filtre') + ' (sauvegarde.json)|sauvegarde.json', '.json');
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
    SuppressibleMsgBox(CustomMessage('Protege'), mbError, MB_OK, IDOK);
    Result := False;
  end;
  if (PageID = Reprise.ID) and (Reprise.Values[0] <> '') and not FileExists(Reprise.Values[0]) then begin
    SuppressibleMsgBox(CustomMessage('Absent'), mbError, MB_OK, IDOK);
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
    Result := CustomMessage('Ouvert');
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
    SuppressibleMsgBox(CustomMessage('CopieRatee') + #13#10 + De, mbError, MB_OK, IDOK);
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
    SuppressibleMsgBox(CustomMessage('Ouvert'), mbError, MB_OK, IDOK);
end;

procedure RetirerRaccourci(Lien: String);
begin
  if CompareText(CibleRaccourci(Lien), ExpandConstant('{app}')) = 0 then
    DeleteFile(Lien);
end;

{ Le cache du jeu a des chemins de plus de 260 caractères, que DelTree laisse. }
procedure Vider(Dossier: String);
var
  Code: Integer;
begin
  if DirExists(Dossier) and not DelTree(Dossier, True, True, True) then
    Exec(ExpandConstant('{cmd}'), '/d /c rd /s /q "\\?\' + Dossier + '"', '', SW_HIDE, ewWaitUntilTerminated, Code);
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
    Effacer := TaskDialogMsgBox(CustomMessage('Garder'), FmtMessage(CustomMessage('Gardees'), [Jeu + 'sauvegarde']), mbConfirmation, MB_YESNO, [CustomMessage('GarderOui'), CustomMessage('GarderNon')], 0) = IDNO;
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
    Vider(Jeu + 'sauvegarde')
  else
    Vider(Jeu + 'sauvegarde\cache');
end;
