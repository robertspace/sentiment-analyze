#!/bin/sh
# Run the sentiment API from this folder (macOS/Linux).
# First run creates ./venv, installs dependencies and extracts model.zip.
set -e

APP_PORT="${APP_PORT:-8100}"
cd "$(dirname "$0")"

if [ ! -x venv/bin/uvicorn ]; then
    command -v python3 >/dev/null 2>&1 || { echo "ERROR: python3 not found (need 3.10+)"; exit 1; }
    python3 -c 'import sys; sys.exit(0 if sys.version_info >= (3, 10) else 1)' || { echo "ERROR: Python 3.10+ required"; exit 1; }
    echo "[1/3] Creating virtual environment..."
    python3 -m venv venv
    echo "[2/3] Installing dependencies (CPU torch)..."
    venv/bin/python -m pip install --upgrade pip -q
    venv/bin/python -m pip install torch --index-url https://download.pytorch.org/whl/cpu -q
    venv/bin/python -m pip install -r requirements.txt -q
fi

if [ ! -f model/config.json ]; then
    [ "$(wc -c < model.zip)" -gt 1000000 ] || { echo "ERROR: model.zip is a Git LFS pointer. Run: git lfs install && git lfs pull"; exit 1; }
    echo "[3/3] Extracting model..."
    python3 -c 'import zipfile; zipfile.ZipFile("model.zip").extractall("model")'
fi

echo "Sentiment API: http://localhost:$APP_PORT  (Ctrl+C to stop)"
exec venv/bin/uvicorn server:app --host 0.0.0.0 --port "$APP_PORT"
