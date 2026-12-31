# Fabrique le jeu Windows (dossier prêt à jouer, zip et installateur) puis vérifie que le zip s'ouvre.
# Le zip sert à la mise à jour en jeu : les deux fichiers se publient ensemble.
# Usage : powershell -ExecutionPolicy Bypass -File outils\paquet.ps1 -Godot <godot_console.exe>
param([Parameter(Mandatory = $true)][string]$Godot, [string]$Iscc = 'D:\OpenSkiTour\outils\innosetup\ISCC.exe')
$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
$build = Join-Path $racine 'build'
$sortie = Join-Path $build 'GrandDomaine'
$zip = Join-Path $build 'GrandDomaine-windows.zip'
$essai = Join-Path $build 'essai'
$version = [regex]::Match([IO.File]::ReadAllText("$racine\game\project.godot"), 'config/version="([\d.]+)"').Groups[1].Value
if (-not (Test-Path $Iscc)) { throw "Inno Setup introuvable : $Iscc (https://jrsoftware.org/isdl.php)" }

foreach ($chemin in $sortie, $zip, $essai) {
    if (Test-Path $chemin) { Remove-Item -Recurse -Force $chemin }
}
New-Item -ItemType Directory -Force "$sortie\licences" | Out-Null

# Lanceur : contrôle Vulkan puis jeu, compilé par le C# fourni avec Windows.
& "$env:SystemRoot\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ /codepage:65001 /r:System.Management.dll "/win32icon:$racine\game\icon.ico" "/out:$sortie\GrandDomaine-Lanceur.exe" "$racine\outils\installateur\Lanceur.cs"
if ($LASTEXITCODE -ne 0) { throw 'Le lanceur ne se compile pas' }

function Lancer([string[]]$arguments) {
    # Godot écrit ses avertissements sur la sortie d'erreur : seul le code de retour compte.
    $ErrorActionPreference = 'Continue'
    & $Godot @arguments 2>&1 | ForEach-Object { "$_" } | Select-Object -Last 15 | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Godot a échoué ($LASTEXITCODE) : $arguments" }
}
Lancer '--headless', '--path', "$racine\game", '--import'
Lancer '--headless', '--path', "$racine\game", '--export-release', 'Windows', "$sortie\GrandDomaine.exe"
Lancer '--headless', '--path', "$racine\game", '-s', "$racine\outils\licences.gd", '--', "$sortie\licences\Godot.txt"

Get-ChildItem "$racine\game\fonts" -Filter '*OFL*.txt' | Copy-Item -Destination "$sortie\licences"
$utf8 = New-Object System.Text.UTF8Encoding $false
foreach ($nom in 'Jouer.bat', 'Installer.bat', 'Desinstaller.bat', 'LISEZMOI.txt') {
    $texte = [IO.File]::ReadAllText("$racine\outils\$nom", $utf8).Replace('{VERSION}', $version) -replace "`r?`n", "`r`n"
    [IO.File]::WriteAllText("$sortie\$nom", $texte, $utf8)
}
foreach ($nom in 'GrandDomaine.exe', 'GrandDomaine.pck', 'GrandDomaine-Lanceur.exe', 'Jouer.bat') {
    if (-not (Test-Path "$sortie\$nom")) { throw "Fichier manquant : $nom" }
}

# installer.ps1 garde son BOM : sans lui, PowerShell 5.1 abîme les accents.
Copy-Item "$racine\outils\installer.ps1" $sortie
$empreintes = Get-ChildItem $sortie -Recurse -File | ForEach-Object { "$((Get-FileHash $_.FullName).Hash)  $($_.FullName.Substring($sortie.Length + 1))" }
[IO.File]::WriteAllLines("$sortie\empreintes.txt", [string[]]$empreintes, $utf8)

# tar.exe, fourni avec Windows, écrit un zip classique avec des / dans les chemins.
& "$env:SystemRoot\System32\tar.exe" -a -c -f $zip -C $build GrandDomaine
if ($LASTEXITCODE -ne 0) { throw 'Création du zip impossible' }

# Épreuve : extraction par le composant de l'Explorateur, puis comparaison fichier par fichier.
New-Item -ItemType Directory -Force $essai | Out-Null
$shell = New-Object -ComObject Shell.Application
$shell.NameSpace($essai).CopyHere($shell.NameSpace($zip).Items(), 0x614)
$originaux = Get-ChildItem $sortie -Recurse -File
foreach ($fichier in $originaux) {
    $copie = $fichier.FullName.Replace($sortie, "$essai\GrandDomaine")
    if (-not (Test-Path $copie)) { throw "Absent après extraction : $copie" }
    if ((Get-FileHash $fichier.FullName).Hash -ne (Get-FileHash $copie).Hash) { throw "Différent après extraction : $copie" }
}
# L'installateur lui-même, depuis le zip extrait : installation, puis mise à jour qui garde la partie.
$jeu = Join-Path $essai "Un dossier d'été & co"
foreach ($tour in 1, 2) {
    & cmd.exe /c "`"$essai\GrandDomaine\Installer.bat`" -Silencieux -SansRaccourci -Dossier `"$jeu`"" | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Installateur en échec (tour $tour)" }
    foreach ($ligne in $empreintes) {
        $h, $nom = $ligne -split '  ', 2
        if ((Get-FileHash -LiteralPath (Join-Path $jeu $nom)).Hash -ne $h) { throw "Mal installé : $nom" }
    }
    if ($tour -eq 1) {
        New-Item -ItemType Directory -Force "$jeu\sauvegarde" | Out-Null
        [IO.File]::WriteAllText("$jeu\sauvegarde\sauvegarde.json", 'partie')
    }
}
& cmd.exe /c "`"$jeu\Desinstaller.bat`" -Silencieux" | Out-Null
if ([IO.File]::ReadAllText("$jeu\sauvegarde\sauvegarde.json") -ne 'partie') { throw 'Sauvegarde perdue' }
if (Test-Path -LiteralPath "$jeu\GrandDomaine.exe") { throw 'Désinstallation incomplète' }
Remove-Item -Recurse -Force $essai
$taille = [math]::Round((Get-Item $zip).Length / 1MB, 1)

& $Iscc /Q "/DVersion=$version" "/DJeu=$sortie" "/DSortie=$build" "/DIcone=$racine\game\icon.ico" "$racine\outils\installateur\installateur.iss"
if ($LASTEXITCODE -ne 0) { throw 'Installateur impossible à fabriquer' }
"INSTALLATEUR OK : $([math]::Round((Get-Item "$build\GrandDomaine-Installation.exe").Length / 1MB, 1)) Mo"
"ZIP OK : $($originaux.Count) fichiers, $taille Mo, SHA-256 $((Get-FileHash $zip).Hash)"
