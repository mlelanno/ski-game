@echo off
rem Lance le jeu en gardant tous ses fichiers dans ce dossier (rien dans AppData).
cd /d "%~dp0"
if not exist "sauvegarde\cache" mkdir "sauvegarde\cache"
set "APPDATA=%~dp0sauvegarde\cache"
set "LOCALAPPDATA=%~dp0sauvegarde\cache"
set "TEMP=%~dp0sauvegarde\cache"
set "TMP=%~dp0sauvegarde\cache"
start "" "GrandDomaine.exe" %*
