@echo off
:: Vietnamese Sentiment Analysis Service - Windows Start Script

setlocal

set SCRIPT_DIR=%~dp0
set APP_PORT=8100
set VENV_DIR=%SCRIPT_DIR%venv

echo =========================================
echo Vietnamese Sentiment Analysis Service
echo =========================================
echo.

:: Check Python
where python >nul 2>&1
if %errorlevel% neq 0 (
    echo ERROR: Python not found
    echo Install Python 3.10+ from https://www.python.org/downloads/
    pause
    exit /b 1
)

:: Check Python version
python -c "import sys; exit(0 if sys.version_info >= (3,10) else 1)" 2>nul
if %errorlevel% neq 0 (
    echo ERROR: Python 3.10+ required
    python --version
    pause
    exit /b 1
)

echo Using Python:
python --version
echo.

:: Check if venv exists
if not exist "%VENV_DIR%\Scripts\uvicorn.exe" (
    echo =========================================
    echo First-time setup: Installing Sentiment Analyze...
    echo =========================================
    echo.

    echo [1/4] Creating virtual environment...
    python -m venv "%VENV_DIR%"
    if %errorlevel% neq 0 (
        echo Failed to create venv
        pause
        exit /b 1
    )

    echo [2/4] Upgrading pip...
    "%VENV_DIR%\Scripts\python.exe" -m pip install --upgrade pip -q

    echo [3/4] Installing dependencies...
    "%VENV_DIR%\Scripts\python.exe" -m pip install -r "%SCRIPT_DIR%requirements.txt"
)

if not exist "%SCRIPT_DIR%model\config.json" (
    for %%F in ("%SCRIPT_DIR%model.zip") do if %%~zF LSS 1000000 (
        echo ERROR: model.zip is a Git LFS pointer. Run: git lfs install ^&^& git lfs pull
        pause
        exit /b 1
    )
    echo [4/4] Extracting model...
    powershell -NoProfile -Command "Expand-Archive -Force '%SCRIPT_DIR%model.zip' '%SCRIPT_DIR%model'"
)

echo.
echo =========================================
echo Starting Sentiment Analyze API
echo Port: %APP_PORT%
echo Endpoint: http://localhost:%APP_PORT%/analyze
echo Health: http://localhost:%APP_PORT%/health
echo =========================================
echo.
echo Press Ctrl+C to stop
echo.

cd /d "%SCRIPT_DIR%"
"%VENV_DIR%\Scripts\uvicorn.exe" server:app --host 0.0.0.0 --port %APP_PORT%

pause
