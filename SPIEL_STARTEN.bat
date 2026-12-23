@echo off
rem UNDERWORLD - THE AMERICAN DREAM: starts the game on Windows.
rem GitHub takes 100 MB per file at most, so the big files are stored in parts. The first start joins them.
setlocal enableextensions
title UNDERWORLD - THE AMERICAN DREAM
cd /d "%~dp0"

call :join "Underworld.exe" "109167104" "teile\Underworld.exe.01+teile\Underworld.exe.02"
if errorlevel 1 goto broken
call :join "Underworld.pck" "747917220" "teile\Underworld.pck.01+teile\Underworld.pck.02+teile\Underworld.pck.03+teile\Underworld.pck.04+teile\Underworld.pck.05+teile\Underworld.pck.06+teile\Underworld.pck.07+teile\Underworld.pck.08"
if errorlevel 1 goto broken

echo Das Spiel startet ...
start "" "%~dp0Underworld.exe" %*
exit /b 0

:join
rem %1 file, %2 exact size in bytes, %3 parts
for %%A in ("%~1") do if "%%~zA"=="%~2" exit /b 0
echo Erster Start: %~1 wird zusammengesetzt. Bitte kurz warten ...
copy /b /y %~3 "%~1.tmp" >nul
for %%A in ("%~1.tmp") do if not "%%~zA"=="%~2" exit /b 1
move /y "%~1.tmp" "%~1" >nul
exit /b 0

:broken
if exist *.tmp del *.tmp
echo.
echo Fehler: Der Download ist unvollstaendig. Bitte noch einmal herunterladen.
pause
exit /b 1
