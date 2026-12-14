#!/bin/sh
# Sentiment Analyze API - Installation Script
# Works on: macOS, Ubuntu/Debian
#
# Usage:
#   macOS:  sh install.sh
#   Ubuntu: sudo sh install.sh
#
# This script will:
# 1. Install Python 3.10+ and dependencies
# 2. Create virtual environment
# 3. Setup service (systemd on Linux, launchd on macOS)
# Model is bundled in source via Git LFS

set -e

# Config
APP_NAME="sentiment-analyze"
APP_PORT=8100

# Detect OS (POSIX-compatible)
case "$(uname -s)" in
    Darwin*)
        OS="macos"
        APP_DIR="$HOME/.local/$APP_NAME"
        PYTHON_CMD="python3"
        ;;
    Linux*)
        OS="linux"
        APP_DIR="/opt/$APP_NAME"
        PYTHON_CMD="python3"
        APP_USER="www-data"
        ;;
    *)
        echo "Unsupported OS: $(uname -s)"
        exit 1
        ;;
esac

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

echo "=============================================="
echo "Sentiment Analyze API - Installation"
echo "OS: $OS"
echo "Install dir: $APP_DIR"
echo "=============================================="

# Check root on Linux
if [ "$OS" = "linux" ] && [ "$(id -u)" -ne 0 ]; then
    echo "Please run as root on Linux: sudo bash install.sh"
    exit 1
fi

# 1. Install system dependencies
echo ""
echo "[1/5] Installing system dependencies..."

if [ "$OS" = "macos" ]; then
    # Check if Homebrew is installed
    if ! command -v brew > /dev/null 2>&1; then
        echo "Installing Homebrew..."
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    fi
    brew install python3 2>/dev/null || true
else
    apt-get update -qq
    apt-get install -y -qq python3 python3-pip python3-venv curl
fi

# 2. Create app directory and copy source files
echo ""
echo "[2/5] Creating app directory..."
mkdir -p "$APP_DIR"
cp "$SCRIPT_DIR/server.py" "$APP_DIR/"
cp "$SCRIPT_DIR/requirements.txt" "$APP_DIR/"
# Extract bundled model (tracked via Git LFS)
rm -rf "$APP_DIR/model"
unzip -qo "$SCRIPT_DIR/model.zip" -d "$APP_DIR/model"

# 3. Create virtual environment
echo ""
echo "[3/5] Creating virtual environment..."
cd "$APP_DIR"
$PYTHON_CMD -m venv venv
. venv/bin/activate

# 4. Install Python dependencies (CPU-only torch to save disk)
echo ""
echo "[4/5] Installing Python dependencies..."
pip install --upgrade pip -q
pip install torch --index-url https://download.pytorch.org/whl/cpu -q
pip install -r requirements.txt -q

# 5. Setup service
echo ""
echo "[5/5] Setting up service..."

if [ "$OS" = "macos" ]; then
    # macOS: Create launchd plist
    PLIST_FILE="$HOME/Library/LaunchAgents/com.$APP_NAME.plist"
    mkdir -p "$HOME/Library/LaunchAgents"

    cat > "$PLIST_FILE" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.$APP_NAME</string>
    <key>ProgramArguments</key>
    <array>
        <string>$APP_DIR/venv/bin/uvicorn</string>
        <string>server:app</string>
        <string>--host</string>
        <string>0.0.0.0</string>
        <string>--port</string>
        <string>$APP_PORT</string>
    </array>
    <key>WorkingDirectory</key>
    <string>$APP_DIR</string>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>$APP_DIR/stdout.log</string>
    <key>StandardErrorPath</key>
    <string>$APP_DIR/stderr.log</string>
</dict>
</plist>
EOF

    # Load service
    launchctl unload "$PLIST_FILE" 2>/dev/null || true
    launchctl load "$PLIST_FILE"

    echo ""
    echo "=============================================="
    echo "Installation Complete! (macOS)"
    echo "=============================================="
    echo ""
    echo "API endpoint: http://localhost:$APP_PORT"
    echo ""
    echo "Commands:"
    echo "  launchctl list | grep $APP_NAME     # Check status"
    echo "  launchctl stop com.$APP_NAME        # Stop"
    echo "  launchctl start com.$APP_NAME       # Start"
    echo "  tail -f $APP_DIR/stdout.log         # View logs"

else
    # Linux: Create systemd service
    cat > /etc/systemd/system/$APP_NAME.service << EOF
[Unit]
Description=Vietnamese Sentiment API
After=network.target

[Service]
Type=simple
User=$APP_USER
WorkingDirectory=$APP_DIR
ExecStart=$APP_DIR/venv/bin/uvicorn server:app --host 0.0.0.0 --port $APP_PORT
Restart=always
RestartSec=10
Environment=PYTHONUNBUFFERED=1

[Install]
WantedBy=multi-user.target
EOF

    # Set permissions
    chown -R $APP_USER:$APP_USER $APP_DIR

    # Reload and start service
    systemctl daemon-reload
    systemctl enable $APP_NAME
    systemctl start $APP_NAME

    sleep 3

    echo ""
    echo "=============================================="
    echo "Installation Complete! (Linux)"
    echo "=============================================="
    echo ""
    systemctl status $APP_NAME --no-pager | head -10
    echo ""
    echo "API endpoint: http://localhost:$APP_PORT"
    echo ""
    echo "Commands:"
    echo "  sudo systemctl status $APP_NAME   # Check status"
    echo "  sudo systemctl restart $APP_NAME  # Restart"
    echo "  sudo systemctl stop $APP_NAME     # Stop"
    echo "  sudo journalctl -u $APP_NAME -f   # View logs"
fi

echo ""
echo "Test with:"
echo "  curl -X POST http://localhost:$APP_PORT/analyze \\"
echo "    -H 'Content-Type: application/json' \\"
echo "    -d '{\"conversation\": [{\"role\": \"agent\", \"content\": \"Shop kiểm tra giúp mình nhé\"}, {\"role\": \"customer\", \"content\": \"ok\"}]}'"
echo ""
echo "API docs: http://localhost:$APP_PORT/docs"
echo "=============================================="
