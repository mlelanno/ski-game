# Audit V3 en une commande : tous les modèles, tous les exemplaires posés, la traversée, puis des images de preuve.
# powershell -File game\tests\audit_tout.ps1 [-Stations markstein,niseko] [-Etapes monde,images] [-Familles volant,croise] [-Sortie <dossier>]
# Étapes : modeles, planches, monde, images, assemblages, skieur. « images » et « skieur » relisent le dernier « monde ».
param(
    [string]$Stations = 'markstein,zermatt,tignes_val_disere,jackson_hole,poiana_brasov,niseko',
    [string]$Etapes = 'monde,images,skieur',
    [string]$Familles = '',
    [string]$Motif = '',
    [string]$Racine = (Split-Path (Split-Path $PSScriptRoot)),
    [string]$Sortie = "D:\OpenSkiTour\venv-tmp\audit\$(Split-Path $Racine -Leaf)"
)
$outils = 'D:\OpenSkiTour\outils'
$tests = "$Racine\game\tests"
$env:PYTHONPATH = "$outils\pylib-audit"
$env:NUMBA_CACHE_DIR = 'D:\OpenSkiTour\venv-tmp\audit\numba'
$env:PYTHONIOENCODING = 'utf-8'
$env:PYTHONDONTWRITEBYTECODE = '1'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
$null = New-Item -ItemType Directory -Force $Sortie, "$Sortie\images", $env:NUMBA_CACHE_DIR
Set-Location $Racine

function Python([string]$Script, [string[]]$Suite) {
    & D:\OpenSkiTour\venv\Scripts\python.exe "$tests\$Script" @Suite
    if ($LASTEXITCODE) { throw "$Script a échoué" }
}
function Godot([string]$Scene, [string]$Suite, [string]$Affichage = '--resolution 940x660', [int]$Minutes = 12) {
    $journal = "$Sortie\$Scene.log"
    powershell -NoProfile -ExecutionPolicy Bypass -File "$outils\godot.ps1" -Minutes $Minutes -Journal $journal -Arguments "--path game $Affichage res://tests/$Scene.tscn -- $Suite"
    if ($LASTEXITCODE) { throw "$Scene a échoué, voir $journal" }
}

$faire = $Etapes.Split(',')
if ('modeles' -in $faire) { Python audit_modeles.py (@("$Sortie\modeles") + @($Motif | Where-Object { $_ })) }
if ('planches' -in $faire) { Godot audit_planches "$Sortie\planches $(if ($Familles) { $Familles } else { 'bati,remontees,objets,faune,nature,eau,skieur' }) $Motif" -Minutes 20 }
foreach ($s in $Stations.Split(',')) {
    $monde = "$Sortie\monde\$s"
    if ('monde' -in $faire) {
        Godot audit_export "$s $monde"
        Python audit_monde.py $monde | Tee-Object "$Sortie\monde_$s.txt"
    }
    if ('images' -in $faire) {
        Python audit_points.py (@('defauts', $monde, "$Sortie\points_$s.json", '2') + @($Familles.Split(',') | Where-Object { $_ }))
        Godot audit_vues "$s $Sortie\points_$s.json $Sortie\images\$s"
    }
    if ('assemblages' -in $faire) {
        Python audit_points.py @('assemblages', $monde, "$Sortie\assemblages_$s.json")
        Godot audit_vues "$s $Sortie\assemblages_$s.json $Sortie\images\assemblages_$s"
    }
    if ('skieur' -in $faire) {
        Godot audit_skieur "$s $monde\cibles.json $Sortie\skieur_$s.json" '--headless' 5
        Get-Content "$Sortie\audit_skieur.log" -Encoding UTF8
    }
}