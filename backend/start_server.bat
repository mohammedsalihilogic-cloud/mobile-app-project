@echo off
cd /d %~dp0
set "PYTHON=%~dp0.venv-ai-phase1\Scripts\python.exe"
if not exist "%PYTHON%" (
    echo Backend environment is missing: .venv-ai-phase1
    exit /b 1
)
"%PYTHON%" -c "from paddleocr import PaddleOCR" >nul 2>nul
if errorlevel 1 (
    echo PaddleOCR is unavailable in the backend environment.
    echo Install the backend requirements in .venv-ai-phase1 before starting Django.
    exit /b 1
)
"%PYTHON%" manage.py check
if errorlevel 1 exit /b 1
"%PYTHON%" manage.py runserver 0.0.0.0:8000
