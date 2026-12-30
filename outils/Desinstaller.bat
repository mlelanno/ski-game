@echo off
rem Retire le jeu et ses raccourcis. Les sauvegardes, photos et videos restent.
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "installer.ps1" -Desinstaller %* & exit /b