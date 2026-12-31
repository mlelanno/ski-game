@echo off
rem Garde pour les anciens raccourcis et la mise a jour en jeu : le lanceur fait tout.
cd /d "%~dp0"
start "" "GrandDomaine-Lanceur.exe" %*
