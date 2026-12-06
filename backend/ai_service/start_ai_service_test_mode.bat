@echo off
REM Test mode: no models, beeps instead of a voice and a pretend recognizer.
REM Use it to check the app and XAMPP are connected before downloading the models.
cd /d "%~dp0"
call .venv\Scripts\activate.bat
set IGIYA_AI_FAKE=1
python -m uvicorn app:app --host 127.0.0.1 --port 8765
pause
