@echo off
REM ==========================================================================
REM  iGiya AI service (Meta MMS) - ONE-TIME SETUP on the XAMPP computer.
REM  Needs Python 3.12 (3.10-3.13 also work) from https://www.python.org/downloads/
REM  and internet for the downloads (PyTorch ~200 MB, models on first start).
REM  Python does NOT have to be on the PATH: this file finds it by itself.
REM ==========================================================================
setlocal
cd /d "%~dp0"

REM --- find Python: the "py" launcher first (installed with Python from python.org),
REM     then the usual install folders, then "python" on the PATH.
set "PY="
py -3.12 -c "import sys" >nul 2>nul && set "PY=py -3.12"
if not defined PY if exist "%LocalAppData%\Programs\Python\Python312\python.exe" set PY="%LocalAppData%\Programs\Python\Python312\python.exe"
if not defined PY if exist "%ProgramFiles%\Python312\python.exe" set PY="%ProgramFiles%\Python312\python.exe"
if not defined PY py -3.13 -c "import sys" >nul 2>nul && set "PY=py -3.13"
if not defined PY py -3.11 -c "import sys" >nul 2>nul && set "PY=py -3.11"
if not defined PY py -3.10 -c "import sys" >nul 2>nul && set "PY=py -3.10"
if not defined PY python -c "import sys; sys.exit(0 if (3,10) <= sys.version_info[:2] <= (3,13) else 1)" >nul 2>nul && set "PY=python"
if not defined PY (
  echo Python 3.12 was not found.
  echo Install it from https://www.python.org/downloads/release/python-3120/
  echo ^(Windows installer 64-bit^), then run this file again.
  pause
  exit /b 1
)
echo Using Python: %PY%
%PY% --version

if not exist .venv (
  echo Creating the Python environment...
  %PY% -m venv .venv || goto :error
)
call .venv\Scripts\activate.bat || goto :error
python -m pip install --upgrade pip
echo Installing PyTorch (CPU)...
pip install torch torchaudio --index-url https://download.pytorch.org/whl/cpu || goto :error
echo Installing the rest...
pip install -r requirements.txt || goto :error
echo.
echo Done! Now run start_ai_service.bat (the first start downloads the Pangasinan models).
pause
exit /b 0
:error
echo.
echo Setup failed. Check the internet connection, then run this file again.
pause
exit /b 1
