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
            if ($LASTEXITCODE -ne 0) { throw 'Le zip de mise à jour ne s''ouvre pas.' }
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$extrait\GrandDomaine\installer.ps1" -Silencieux -SansRaccourci -Dossier $source
            if ($LASTEXITCODE -ne 0) { throw 'La mise à jour a échoué. Le jeu actuel et ta partie sont intacts.' }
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
        if (Ouvert $source) { throw 'Le jeu est ouvert. Ferme-le puis recommence.' }
        if ((Dire "Retirer Grand Domaine de`n$source ?`n`nLes sauvegardes, photos et vidéos sont gardées." 'YesNo' 'Question') -ne 'Yes') { exit 0 }
        foreach ($r in $raccourcis) { if ((Installe $r) -eq $source) { Remove-Item -LiteralPath $r } }
        foreach ($f in $liste) { Remove-Item -LiteralPath (Join-Path $source $f.Nom) -Force -ErrorAction SilentlyContinue }
        Remove-Item -LiteralPath "$source\empreintes.txt" -Force
        $licences = "$source\licences"
        if ((Test-Path -LiteralPath $licences) -and -not (Get-ChildItem -LiteralPath $licences)) { Remove-Item -LiteralPath $licences }
        [void](Dire "Le jeu est retiré. Tes sauvegardes restent dans`n$source\sauvegarde")
        exit 0
    }

    if (-not [Environment]::Is64BitOperatingSystem) { throw 'Il faut un Windows 64 bits.' }
    if (-not $Dossier) {
        $Dossier = $raccourcis | ForEach-Object { Installe $_ } | Where-Object { $_ } | Select-Object -First 1
        if (-not $Dossier) {
            $Dossier = if (Test-Path 'D:\') { 'D:\GrandDomaine' } else { Join-Path $env:LOCALAPPDATA 'GrandDomaine' }
        }
        if (-not $Silencieux) {
            $rep = Dire "Installer Grand Domaine dans ce dossier ?`n`n$Dossier`n`nNon = choisir un autre dossier." 'YesNoCancel' 'Question'
            if ($rep -eq 'Cancel') { exit 0 }
            if ($rep -eq 'No') {
                $choix = New-Object Windows.Forms.FolderBrowserDialog
                $choix.Description = 'Où installer le jeu ? Un dossier GrandDomaine y sera créé.'
                if ($choix.ShowDialog() -ne 'OK') { exit 0 }
                $Dossier = $choix.SelectedPath
                if (-not (Test-Path -LiteralPath "$Dossier\GrandDomaine.exe")) { $Dossier = Join-Path $Dossier 'GrandDomaine' }
            }
        }
    }
    $Dossier = [IO.Path]::GetFullPath($Dossier).TrimEnd('\')
    if ($Dossier -eq $source.TrimEnd('\')) { throw 'Choisis un autre dossier que celui du zip extrait.' }
    if (Ouvert $Dossier) { throw 'Le jeu est ouvert. Ferme-le puis recommence.' }
    $maj = Test-Path -LiteralPath "$Dossier\GrandDomaine.exe"

    $besoin = ($liste | ForEach-Object { (Get-Item -LiteralPath (Join-Path $source $_.Nom)).Length } | Measure-Object -Sum).Sum + 200MB
    $libre = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Dossier))).AvailableFreeSpace
    if ($libre -lt $besoin) { throw "Il manque de la place : $([math]::Ceiling($besoin / 1MB)) Mo nécessaires, $([math]::Floor($libre / 1MB)) Mo libres." }

    # Tout est copié et vérifié à côté avant de remplacer quoi que ce soit.
    $neuf = "$Dossier\.nouveau"
    if (Test-Path -LiteralPath $neuf) { Remove-Item -LiteralPath $neuf -Recurse -Force }
    $n = 0
    foreach ($f in $liste) {
        Write-Host ("[{0}/{1}] {2}" -f (++$n), $liste.Count, $f.Nom)
        $vers = Join-Path $neuf $f.Nom
        [void][IO.Directory]::CreateDirectory((Split-Path -Parent $vers))
        Copy-Item -LiteralPath (Join-Path $source $f.Nom) -Destination $vers
        if ((Get-FileHash -LiteralPath $vers).Hash -ne $f.Hash) { throw "Fichier abîmé : $($f.Nom). Retélécharge le zip." }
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
        if (-not $Sauvegarde -and -not $Silencieux -and (Dire "As-tu une partie d'une ancienne version à reprendre ?`n`nSi oui, choisis son fichier sauvegarde.json." 'YesNo' 'Question') -eq 'Yes') {
            $choix = New-Object Windows.Forms.OpenFileDialog
            $choix.Filter = 'Sauvegarde (sauvegarde.json)|sauvegarde.json'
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
    $fait = if ($maj) { 'Mise à jour terminée, ta partie est gardée.' } else { 'Installation terminée.' }
    if ($Silencieux) { Write-Host $fait; exit 0 }
    if ((Dire "$fait`n`nLe dossier extrait du zip peut être supprimé.`n`nJouer maintenant ?" 'YesNo' 'Question') -eq 'Yes') {
        Start-Process -FilePath "$Dossier\Jouer.bat" -WorkingDirectory $Dossier -WindowStyle Hidden
    }
} catch {
    [void](Dire "$($_.Exception.Message)" 'OK' 'Error')
    exit 1
}