@echo off
REM ======================================================================
REM  iGiya - let the tablets reach XAMPP on this computer
REM  Run once (double-click). It asks for administrator rights because it
REM  changes Windows Firewall. Then it checks Apache, MySQL and the iGiya
REM  folder, and shows the address to type in the app.
REM ======================================================================
setlocal EnableDelayedExpansion
title iGiya network setup

REM --- ask for administrator rights (needed for the firewall rule) ---
net session >nul 2>&1
if errorlevel 1 (
  echo Asking for administrator rights...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
  exit /b
)

echo.
echo === 1. Windows Firewall ===
REM School Wi-Fi is often marked "Public" in Windows, so the rule covers every profile,
REM but only computers on the same local network (localsubnet) are allowed in.
netsh advfirewall firewall delete rule name="iGiya XAMPP Apache" >nul 2>&1
netsh advfirewall firewall add rule name="iGiya XAMPP Apache" dir=in action=allow protocol=TCP localport=80,8080 remoteip=localsubnet profile=any >nul
if errorlevel 1 (
  echo   [!] Could not add the firewall rule.
) else (
  echo   [OK] Tablets on this Wi-Fi may now reach Apache on port 80 and 8080.
)

echo.
echo === 2. Apache and MySQL ===
set APACHE=0
for /f "tokens=2" %%a in ('netstat -ano ^| findstr /r /c:"TCP.*:80 .*LISTENING"') do set APACHE=80
if "!APACHE!"=="0" for /f "tokens=2" %%a in ('netstat -ano ^| findstr /r /c:"TCP.*:8080 .*LISTENING"') do set APACHE=8080
if "!APACHE!"=="0" (
  echo   [!] Apache is NOT running. Open the XAMPP Control Panel and press Start next to Apache.
  echo       If Apache will not start, another program uses port 80 ^(Skype, IIS, VMware^).
) else (
  echo   [OK] Apache is listening on port !APACHE!.
)
netstat -ano | findstr /r /c:"TCP.*:3306 .*LISTENING" >nul
if errorlevel 1 (
  netstat -ano | findstr /r /c:"TCP.*:3307 .*LISTENING" >nul
  if errorlevel 1 (
    echo   [!] MySQL is NOT running. Press Start next to MySQL in the XAMPP Control Panel.
  ) else (
    echo   [!] MySQL runs on port 3307. Set DB_PORT = 3307 in C:\xampp\htdocs\igiya\api\config.php
  )
) else (
  echo   [OK] MySQL is listening on port 3306.
)

echo.
echo === 3. iGiya server folder ===
set HT=C:\xampp\htdocs\igiya
if exist "%HT%\api\login.php" (
  echo   [OK] %HT%\api\login.php found.
) else (
  echo   [!] %HT%\api\login.php is missing. Run update_server.bat ^(next to this file^).
)

set PORTPART=
if "!APACHE!"=="8080" set PORTPART=:8080
if not "!APACHE!"=="0" (
  echo.
  echo   Answer from http://localhost!PORTPART!/igiya/api/version.php :
  curl -s -m 8 http://localhost!PORTPART!/igiya/api/version.php
  echo.
)

echo.
echo === 4. Address to type on the tablets ===
echo   (Teacher Dashboard - This tablet - Server, or hold the iGiya logo for 3 seconds.
echo    The app's "Find server" button can also find it by itself.)
echo.
for /f "usebackq delims=" %%i in (`powershell -NoProfile -Command "Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -match '^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.)' -and $_.PrefixOrigin -ne 'WellKnown' } | ForEach-Object { $_.IPAddress }"`) do (
  echo      http://%%i!PORTPART!/igiya/api
)
echo.
echo   Use the one on the same Wi-Fi as the tablets. In Chrome on THIS computer use
echo      http://localhost!PORTPART!/igiya/api
echo.
pause
