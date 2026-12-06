@echo off
REM ======================================================================
REM  iGiya - install or update the server files in XAMPP
REM  Copies backend\igiya to C:\xampp\htdocs\igiya, removing old files,
REM  and keeps your config.php (teacher name, secret key, MySQL password)
REM  and the saved Giya voices / recordings in igiya\audio.
REM  Change XAMPP below if XAMPP is not in C:\xampp.
REM ======================================================================
setlocal
set XAMPP=C:\xampp
set SRC=%~dp0..\igiya
set DEST=%XAMPP%\htdocs\igiya

if not exist "%XAMPP%\htdocs" (
  echo [!] %XAMPP%\htdocs not found. Edit XAMPP= in this file.
  pause
  exit /b 1
)
if not exist "%SRC%\api\login.php" (
  echo [!] Run this file from the backend\xampp_tools folder of the iGiya zip.
  pause
  exit /b 1
)

set KEEP=%TEMP%\igiya_keep_%RANDOM%
mkdir "%KEEP%" >nul 2>&1
if exist "%DEST%\api\config.php" (
  copy /y "%DEST%\api\config.php" "%KEEP%\config.php" >nul
  echo Kept your config.php.
)

REM /MIR makes htdocs\igiya exactly like the new folder (old files are removed),
REM except igiya\audio (saved voices and native-speaker recordings) which is kept.
robocopy "%SRC%" "%DEST%" /MIR /XD "%DEST%\audio" /NFL /NDL /NJH /NJS /NP >nul
robocopy "%SRC%\audio" "%DEST%\audio" /E /XC /XN /XO /NFL /NDL /NJH /NJS /NP >nul

if exist "%KEEP%\config.php" (
  copy /y "%KEEP%\config.php" "%DEST%\api\config.php" >nul
  echo Put your config.php back. New settings missing from it use safe defaults.
)
rmdir /s /q "%KEEP%" >nul 2>&1

echo.
echo Done. Check it in a browser: http://localhost/igiya/api/version.php
echo It must say "The iGiya server is up to date."
start "" http://localhost/igiya/api/version.php
pause
