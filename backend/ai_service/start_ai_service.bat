@echo off
REM Starts the iGiya AI service (Meta MMS Pangasinan voice + speech recognition).
REM Keep this window open while the class uses iGiya. Close it to stop.
REM To use only the voice on a slow PC, run:  set IGIYA_LOAD_ASR=0  before starting.
cd /d "%~dp0"
if not exist .venv (
  echo Run setup_ai_service.bat first.
  pause
  exit /b 1
)
call .venv\Scripts\activate.bat
REM The woman's voice needs Praat (praat-parselmouth): installed here once if it is missing.
python -c "import parselmouth" >nul 2>nul || (echo Installing praat-parselmouth for the woman's voice... & pip install praat-parselmouth)
echo Starting the iGiya AI service on http://127.0.0.1:8765 ...
echo The first start downloads the models (voice ~150 MB, speech recognition ~4 GB).
python -m uvicorn app:app --host 127.0.0.1 --port 8765
pause
