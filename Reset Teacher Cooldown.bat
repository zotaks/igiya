@echo off
setlocal
set "IGIYA_XAMPP=C:\xampp"
if not "%~1"=="" set "IGIYA_XAMPP=%~1"
set "IGIYA_PHP=%IGIYA_XAMPP%\php\php.exe"
set "IGIYA_CONFIG=%IGIYA_XAMPP%\htdocs\igiya\api\config.php"

if not exist "%IGIYA_PHP%" (
    echo Could not find XAMPP PHP at "%IGIYA_PHP%".
    goto failed
)
if not exist "%IGIYA_CONFIG%" (
    echo Could not find the deployed iGiya configuration at "%IGIYA_CONFIG%".
    goto failed
)

"%IGIYA_PHP%" -c "%IGIYA_XAMPP%\php\php.ini" "%~dp0reset_teacher_cooldown.php" "%IGIYA_CONFIG%"
if errorlevel 1 goto failed
pause
exit /b 0

:failed
echo Teacher cooldown reset failed.
pause
exit /b 1
