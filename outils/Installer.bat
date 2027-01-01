@echo off
rem Installe ou met a jour Grand Domaine. Aucun droit administrateur, rien dans le registre.
cd /d "%~dp0"
if not exist "installer.ps1" goto zip
if not exist "GrandDomaine.pck" goto zip
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "installer.ps1" %*
exit /b %errorlevel%
:zip
echo.
echo  Le zip n'est pas encore extrait.
echo  Clic droit sur le zip, "Extraire tout", puis relancer Installer.bat.
echo.
echo  The zip has not been extracted yet.
echo  Right-click the zip, "Extract All", then run Installer.bat again.
echo.
pause
exit /b 1