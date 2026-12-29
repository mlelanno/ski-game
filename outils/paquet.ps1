# Fabrique le jeu Windows (dossier prêt à jouer + zip) puis vérifie que le zip s'ouvre.
# Usage : powershell -ExecutionPolicy Bypass -File outils\paquet.ps1 -Godot <godot_console.exe>
param([Parameter(Mandatory = $true)][string]$Godot)
$ErrorActionPreference = 'Stop'
$racine = Split-Path -Parent $PSScriptRoot
$build = Join-Path $racine 'build'
$sortie = Join-Path $build 'GrandDomaine'
$zip = Join-Path $build 'GrandDomaine-windows.zip'
$essai = Join-Path $build 'essai'

foreach ($chemin in $sortie, $zip, $essai) {
    if (Test-Path $chemin) { Remove-Item -Recurse -Force $chemin }
}
New-Item -ItemType Directory -Force "$sortie\licences" | Out-Null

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
foreach ($nom in 'Jouer.bat', 'LISEZMOI.txt') {
    $texte = [IO.File]::ReadAllText("$racine\outils\$nom", $utf8) -replace "`r?`n", "`r`n"
    [IO.File]::WriteAllText("$sortie\$nom", $texte, $utf8)
}
foreach ($nom in 'GrandDomaine.exe', 'GrandDomaine.pck', 'Jouer.bat') {
    if (-not (Test-Path "$sortie\$nom")) { throw "Fichier manquant : $nom" }
}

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
Remove-Item -Recurse -Force $essai
$taille = [math]::Round((Get-Item $zip).Length / 1MB, 1)
"ZIP OK : $($originaux.Count) fichiers, $taille Mo, SHA-256 $((Get-FileHash $zip).Hash)"
