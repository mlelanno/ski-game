# Installe, met à jour ou retire Grand Domaine. Lancé par Installer.bat et Desinstaller.bat.
# Appelé par le jeu pour se mettre à jour : -Zip <nouveau zip> -Attendre <numéro du processus du jeu>.
# Sans fenêtre : installer.ps1 -Dossier D:\GrandDomaine -Silencieux [-Sauvegarde ancien\sauvegarde.json] [-SansRaccourci]
param([string]$Dossier, [string]$Sauvegarde, [switch]$Silencieux, [switch]$SansRaccourci, [switch]$Desinstaller, [string]$Zip, [int]$Attendre)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
[Windows.Forms.Application]::EnableVisualStyles()
$source = $PSScriptRoot
$titre = 'Grand Domaine'
$raccourcis = foreach ($lieu in 'Desktop', 'Programs') { Join-Path ([Environment]::GetFolderPath($lieu)) 'Grand Domaine.lnk' }

# Textes dans la langue de Windows : français, anglais, espagnol, allemand, italien, russe, chinois ; anglais sinon.
$langue = [array]::IndexOf(@('fr', 'en', 'es', 'de', 'it', 'ru', 'zh'), (Get-UICulture).TwoLetterISOLanguageName)
if ($langue -lt 0) { $langue = 1 }
$mots = @{
    zip = @('Le zip de mise à jour ne s''ouvre pas.', 'The update zip cannot be opened.', 'El zip de la actualización no se abre.', 'Die Zip-Datei des Updates lässt sich nicht öffnen.', 'Lo zip dell''aggiornamento non si apre.', 'Архив обновления не открывается.', '更新压缩包无法打开。')
    rate = @('La mise à jour a échoué. Le jeu actuel et ta partie sont intacts.', 'The update failed. Your current game and progress are intact.', 'La actualización ha fallado. El juego actual y tu partida están intactos.', 'Das Update ist fehlgeschlagen. Das Spiel und dein Spielstand sind unverändert.', 'L''aggiornamento non è riuscito. Il gioco attuale e la tua partita sono intatti.', 'Обновление не удалось. Игра и сохранение не пострадали.', '更新失败。当前游戏和存档完好无损。')
    ouvert = @('Le jeu est ouvert. Ferme-le puis recommence.', 'The game is running. Close it, then try again.', 'El juego está abierto. Ciérralo y vuelve a intentarlo.', 'Das Spiel läuft noch. Schließe es und versuche es noch einmal.', 'Il gioco è aperto. Chiudilo e riprova.', 'Игра запущена. Закрой её и повтори попытку.', '游戏正在运行。请关闭后重试。')
    retirer = @('Retirer Grand Domaine de ce dossier ? Les sauvegardes, photos et vidéos sont gardées.', 'Remove Grand Domaine from this folder? Saved games, photos and videos are kept.', '¿Quitar Grand Domaine de esta carpeta? Las partidas, fotos y vídeos se conservan.', 'Grand Domaine aus diesem Ordner entfernen? Spielstände, Fotos und Videos bleiben erhalten.', 'Rimuovere Grand Domaine da questa cartella? Partite, foto e video vengono conservati.', 'Удалить Grand Domaine из этой папки? Сохранения, фото и видео останутся.', '要从此文件夹移除 Grand Domaine 吗？存档、照片和视频会保留。')
    retire = @('Le jeu est retiré. Tes sauvegardes restent dans', 'The game has been removed. Your saved games stay in', 'El juego se ha quitado. Tus partidas siguen en', 'Das Spiel wurde entfernt. Deine Spielstände bleiben in', 'Il gioco è stato rimosso. Le tue partite restano in', 'Игра удалена. Сохранения остались в папке', '游戏已移除。存档仍保存在')
    bits = @('Il faut un Windows 64 bits.', '64-bit Windows is required.', 'Hace falta un Windows de 64 bits.', 'Ein 64-Bit-Windows ist erforderlich.', 'Serve un Windows a 64 bit.', 'Нужна 64-разрядная Windows.', '需要 64 位 Windows。')
    ici = @('Installer Grand Domaine dans ce dossier ?', 'Install Grand Domaine in this folder?', '¿Instalar Grand Domaine en esta carpeta?', 'Grand Domaine in diesem Ordner installieren?', 'Installare Grand Domaine in questa cartella?', 'Установить Grand Domaine в эту папку?', '将 Grand Domaine 安装到此文件夹吗？')
    non = @('Non = choisir un autre dossier.', 'No = choose another folder.', 'No = elegir otra carpeta.', 'Nein = anderen Ordner wählen.', 'No = scegliere un''altra cartella.', 'Нет = выбрать другую папку.', '否 = 选择其他文件夹。')
    ou = @('Où installer le jeu ? Un dossier GrandDomaine y sera créé.', 'Where should the game be installed? A GrandDomaine folder will be created there.', '¿Dónde instalar el juego? Se creará una carpeta GrandDomaine.', 'Wo soll das Spiel installiert werden? Dort wird ein Ordner GrandDomaine angelegt.', 'Dove installare il gioco? Verrà creata una cartella GrandDomaine.', 'Куда установить игру? Там будет создана папка GrandDomaine.', '游戏安装到哪里？将在该处新建 GrandDomaine 文件夹。')
    autre = @('Choisis un autre dossier que celui du zip extrait.', 'Choose a folder other than the extracted zip.', 'Elige una carpeta distinta de la del zip extraído.', 'Wähle einen anderen Ordner als den der entpackten Zip-Datei.', 'Scegli una cartella diversa da quella dello zip estratto.', 'Выбери другую папку, не ту, куда распакован архив.', '请选择解压目录以外的文件夹。')
    place = @('Il manque de la place. Mo nécessaires / libres :', 'Not enough space. MB needed / free:', 'Falta espacio. MB necesarios / libres:', 'Zu wenig Speicherplatz. MB benötigt / frei:', 'Spazio insufficiente. MB necessari / liberi:', 'Недостаточно места. МБ нужно / свободно:', '空间不足。所需 / 可用 MB：')
    abime = @('Fichier abîmé, retélécharge le zip :', 'Damaged file, download the zip again:', 'Archivo dañado, vuelve a descargar el zip:', 'Beschädigte Datei, lade die Zip-Datei noch einmal herunter:', 'File danneggiato, scarica di nuovo lo zip:', 'Файл повреждён, скачай архив ещё раз:', '文件已损坏，请重新下载压缩包：')
    reprendre = @('As-tu une partie d''une ancienne version à reprendre ? Si oui, choisis son fichier sauvegarde.json.', 'Do you have a saved game from an older version? If so, choose its sauvegarde.json file.', '¿Tienes una partida de una versión anterior? Si es así, elige su archivo sauvegarde.json.', 'Hast du einen Spielstand aus einer älteren Version? Wenn ja, wähle die Datei sauvegarde.json.', 'Hai una partita di una vecchia versione da riprendere? Se sì, scegli il suo file sauvegarde.json.', 'Есть сохранение из старой версии? Если да, выбери файл sauvegarde.json.', '有旧版本的存档要继承吗？如有，请选择 sauvegarde.json 文件。')
    sauvegarde = @('Sauvegarde', 'Saved game', 'Partida guardada', 'Spielstand', 'Salvataggio', 'Сохранение', '存档')
    maj = @('Mise à jour terminée, ta partie est gardée.', 'Update complete, your progress is kept.', 'Actualización terminada, tu partida se conserva.', 'Update abgeschlossen, dein Spielstand bleibt erhalten.', 'Aggiornamento completato, la tua partita è conservata.', 'Обновление завершено, сохранение осталось.', '更新完成，存档已保留。')
    fait = @('Installation terminée.', 'Installation complete.', 'Instalación terminada.', 'Installation abgeschlossen.', 'Installazione completata.', 'Установка завершена.', '安装完成。')
    supprimer = @('Le dossier extrait du zip peut être supprimé.', 'The folder extracted from the zip can be deleted.', 'La carpeta extraída del zip se puede borrar.', 'Der entpackte Zip-Ordner kann gelöscht werden.', 'La cartella estratta dallo zip si può eliminare.', 'Папку, распакованную из архива, можно удалить.', '解压出的文件夹可以删除。')
    jouer = @('Jouer maintenant ?', 'Play now?', '¿Jugar ahora?', 'Jetzt spielen?', 'Giocare ora?', 'Играть сейчас?', '现在开始游戏吗？')
}
function Mot([string]$cle) { return $mots[$cle][$langue] }

function Dire([string]$texte, [string]$boutons = 'OK', [string]$image = 'Information') {
    if ($Silencieux) { Write-Host $texte; return 'Yes' }
    return [string][Windows.Forms.MessageBox]::Show($texte, $titre, $boutons, $image)
}
function Installe([string]$ou) {
    # Dossier du jeu visé par un raccourci, vide s'il n'existe plus.
    if (-not (Test-Path -LiteralPath $ou)) { return '' }
    $cible = (New-Object -ComObject WScript.Shell).CreateShortcut($ou).TargetPath
    if ($cible -and (Test-Path -LiteralPath $cible)) { return Split-Path -Parent $cible }
    return ''
}
function Ouvert([string]$ou) {
    $exe = Join-Path $ou 'GrandDomaine.exe'
    return [bool](Get-Process GrandDomaine -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe })
}

try {
    if ($Zip) {
        # Mise à jour depuis le jeu : attendre sa fermeture, extraire, puis laisser faire le nouvel installateur.
        if ($Attendre) { Wait-Process -Id $Attendre -Timeout 60 -ErrorAction SilentlyContinue }
        $extrait = "$source\.maj"
        try {
            if (Test-Path -LiteralPath $extrait) { Remove-Item -LiteralPath $extrait -Recurse -Force }
            [void][IO.Directory]::CreateDirectory($extrait)
            & "$env:SystemRoot\System32\tar.exe" -x -f $Zip -C $extrait
            if ($LASTEXITCODE -ne 0) { throw (Mot 'zip') }
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$extrait\GrandDomaine\installer.ps1" -Silencieux -SansRaccourci -Dossier $source
            if ($LASTEXITCODE -ne 0) { throw (Mot 'rate') }
        } finally {
            Remove-Item -LiteralPath $extrait, $Zip -Recurse -Force -ErrorAction SilentlyContinue
            if (-not $Silencieux) { Start-Process -FilePath "$source\Jouer.bat" -WorkingDirectory $source -WindowStyle Hidden }
        }
        exit 0
    }
    # Liste des fichiers du jeu et leurs empreintes, écrite par paquet.ps1.
    $liste = @(Get-Content -LiteralPath "$source\empreintes.txt" -Encoding UTF8 | Where-Object { $_ } | ForEach-Object {
        $h, $nom = $_ -split '  ', 2
        [pscustomobject]@{ Hash = $h; Nom = $nom }
    })

    if ($Desinstaller -and (Test-Path -LiteralPath "$source\unins000.exe")) {
        # Posé par GrandDomaine-Installation.exe : son désinstallateur nettoie aussi la liste de Windows.
        if ($Silencieux) { Start-Process "$source\unins000.exe" '/VERYSILENT' -Wait } else { Start-Process "$source\unins000.exe" }
        exit 0
    }
    if ($Desinstaller) {
        if (Ouvert $source) { throw (Mot 'ouvert') }
        if ((Dire "$(Mot 'retirer')`n`n$source" 'YesNo' 'Question') -ne 'Yes') { exit 0 }
        foreach ($r in $raccourcis) { if ((Installe $r) -eq $source) { Remove-Item -LiteralPath $r } }
        foreach ($f in $liste) { Remove-Item -LiteralPath (Join-Path $source $f.Nom) -Force -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath "$source\empreintes.txt" -Force
        $licences = "$source\licences"
        if ((Test-Path -LiteralPath $licences) -and -not (Get-ChildItem -LiteralPath $licences)) { Remove-Item -LiteralPath $licences }
        [void](Dire "$(Mot 'retire')`n$source\sauvegarde")
        exit 0
    }

    if (-not [Environment]::Is64BitOperatingSystem) { throw (Mot 'bits') }
    if (-not $Dossier) {
        $Dossier = $raccourcis | ForEach-Object { Installe $_ } | Where-Object { $_ } | Select-Object -First 1
        if (-not $Dossier) {
            $Dossier = if (Test-Path 'D:\') { 'D:\GrandDomaine' } else { Join-Path $env:LOCALAPPDATA 'GrandDomaine' }
        }
        if (-not $Silencieux) {
            $rep = Dire "$(Mot 'ici')`n`n$Dossier`n`n$(Mot 'non')" 'YesNoCancel' 'Question'
            if ($rep -eq 'Cancel') { exit 0 }
            if ($rep -eq 'No') {
                $choix = New-Object Windows.Forms.FolderBrowserDialog
                $choix.Description = (Mot 'ou')
                if ($choix.ShowDialog() -ne 'OK') { exit 0 }
                $Dossier = $choix.SelectedPath
                if (-not (Test-Path -LiteralPath "$Dossier\GrandDomaine.exe")) { $Dossier = Join-Path $Dossier 'GrandDomaine' }
            }
        }
    }
    $Dossier = [IO.Path]::GetFullPath($Dossier).TrimEnd('\')
    if ($Dossier -eq $source.TrimEnd('\')) { throw (Mot 'autre') }
    if (Ouvert $Dossier) { throw (Mot 'ouvert') }
    $maj = Test-Path -LiteralPath "$Dossier\GrandDomaine.exe"

    $besoin = ($liste | ForEach-Object { (Get-Item -LiteralPath (Join-Path $source $_.Nom)).Length } | Measure-Object -Sum).Sum + 200MB
    $libre = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Dossier))).AvailableFreeSpace
    if ($libre -lt $besoin) { throw "$(Mot 'place') $([math]::Ceiling($besoin / 1MB)) / $([math]::Floor($libre / 1MB))" }

    # Tout est copié et vérifié à côté avant de remplacer quoi que ce soit.
    $neuf = "$Dossier\.nouveau"
    if (Test-Path -LiteralPath $neuf) { Remove-Item -LiteralPath $neuf -Recurse -Force }
    $n = 0
    foreach ($f in $liste) {
        Write-Host ("[{0}/{1}] {2}" -f (++$n), $liste.Count, $f.Nom)
        $vers = Join-Path $neuf $f.Nom
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $vers))
        Copy-Item -LiteralPath (Join-Path $source $f.Nom) -Destination $vers
        if ((Get-FileHash -LiteralPath $vers).Hash -ne $f.Hash) { throw "$(Mot 'abime') $($f.Nom)" }
        Unblock-File -LiteralPath $vers
    }
    $partie = "$Dossier\sauvegarde\sauvegarde.json"
    if (Test-Path -LiteralPath $partie) {
        Copy-Item -LiteralPath $partie -Destination "$Dossier\sauvegarde\sauvegarde-avant-maj.json" -Force
    }
    foreach ($f in $liste) {
        $vers = Join-Path $Dossier $f.Nom
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $vers))
        Move-Item -LiteralPath (Join-Path $neuf $f.Nom) -Destination $vers -Force
    }
    Copy-Item -LiteralPath "$source\empreintes.txt" -Destination $Dossier -Force
    Remove-Item -LiteralPath $neuf -Recurse -Force

    if (-not (Test-Path -LiteralPath $partie)) {
        if (-not $Sauvegarde -and -not $Silencieux -and (Dire (Mot 'reprendre') 'YesNo' 'Question') -eq 'Yes') {
            $choix = New-Object Windows.Forms.OpenFileDialog
            $choix.Filter = "$(Mot 'sauvegarde') (sauvegarde.json)|sauvegarde.json"
            if ($choix.ShowDialog() -eq 'OK') { $Sauvegarde = $choix.FileName }
        }
        if ($Sauvegarde) {
            [void][IO.Directory]::CreateDirectory((Split-Path -Parent $partie))
            Copy-Item -LiteralPath $Sauvegarde -Destination $partie
        }
    }
    # Version affichée par Windows dans la liste des applications, si le jeu y est inscrit.
    $fiche = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\OpenSkiTour.GrandDomaine_is1'
    if ((Test-Path $fiche) -and "$((Get-ItemProperty $fiche).InstallLocation)".TrimEnd('\') -eq $Dossier) {
        $v = (Get-Item -LiteralPath "$Dossier\GrandDomaine.exe").VersionInfo
        Set-ItemProperty $fiche DisplayVersion "$($v.ProductMajorPart).$($v.ProductMinorPart).$($v.ProductBuildPart)"
    }
    if (-not $SansRaccourci) {
        foreach ($r in $raccourcis) {
            $lien = (New-Object -ComObject WScript.Shell).CreateShortcut($r)
            $lien.TargetPath = "$Dossier\GrandDomaine-Lanceur.exe"
            $lien.WorkingDirectory = $Dossier
            $lien.IconLocation = "$Dossier\GrandDomaine.exe,0"
            $lien.Save()
        }
    }
    $fait = if ($maj) { Mot 'maj' } else { Mot 'fait' }
    if ($Silencieux) { Write-Host $fait; exit 0 }
    if ((Dire "$fait`n`n$(Mot 'supprimer')`n`n$(Mot 'jouer')" 'YesNo' 'Question') -eq 'Yes') {
        Start-Process -FilePath "$Dossier\Jouer.bat" -WorkingDirectory $Dossier -WindowStyle Hidden
    }
} catch {
    [void](Dire "$($_.Exception.Message)" 'OK' 'Error')
    exit 1
}