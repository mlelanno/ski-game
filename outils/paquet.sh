#!/bin/bash
# Fabrique build/GrandDomaine-windows.zip (jeu exporté, lanceur, notice, licences).
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=build/GrandDomaine
rm -rf "$OUT" build/GrandDomaine-windows.zip
mkdir -p "$OUT/licences"
godot --headless --path game --export-release Windows "../$OUT/GrandDomaine.exe"
godot --headless --path game -s "$PWD/outils/licences.gd" -- "$PWD/$OUT/licences/Godot.txt"
cp game/fonts/OFL.txt "$OUT/licences/Nunito-OFL.txt"
sed 's/\r$//; s/$/\r/' outils/Jouer.bat > "$OUT/Jouer.bat"
sed 's/\r$//; s/$/\r/' outils/LISEZMOI.txt > "$OUT/LISEZMOI.txt"
(cd build && zip -qr GrandDomaine-windows.zip GrandDomaine)
ls -lh build/GrandDomaine-windows.zip
