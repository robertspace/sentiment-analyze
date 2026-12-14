#!/bin/bash
# Sentiment Analyze API - Uninstall Script
# Works on: macOS, Ubuntu/Debian
#
# Usage:
#   macOS:  bash uninstall.sh
#   Ubuntu: sudo bash uninstall.sh

set -e

APP_NAME="sentiment-analyze"

# Detect OS
if [[ "$OSTYPE" == "darwin"* ]]; then
    OS="macos"
    APP_DIR="$HOME/.local/$APP_NAME"
    PLIST_FILE="$HOME/Library/LaunchAgents/com.$APP_NAME.plist"
elif [[ "$OSTYPE" == "linux-gnu"* ]]; then
    OS="linux"
    APP_DIR="/opt/$APP_NAME"
else
    echo "Unsupported OS: $OSTYPE"
    exit 1
fi

echo "=============================================="
echo "Sentiment Analyze API - Uninstall"
echo "OS: $OS"
echo "=============================================="

# Check root on Linux
if [[ "$OS" == "linux" && "$EUID" -ne 0 ]]; then
    echo "Please run as root on Linux: sudo bash uninstall.sh"
    exit 1
fi

# Stop and remove service
echo ""
echo "Stopping service..."

if [[ "$OS" == "macos" ]]; then
    launchctl unload "$PLIST_FILE" 2>/dev/null || true
    rm -f "$PLIST_FILE"
    echo "Removed: $PLIST_FILE"
else
    systemctl stop $APP_NAME 2>/dev/null || true
    systemctl disable $APP_NAME 2>/dev/null || true
    rm -f /etc/systemd/system/$APP_NAME.service
    systemctl daemon-reload
    echo "Removed: /etc/systemd/system/$APP_NAME.service"
fi

# Remove app directory
echo ""
echo "Removing app directory..."
rm -rf "$APP_DIR"
echo "Removed: $APP_DIR"

echo ""
echo "=============================================="
echo "Uninstall Complete!"
echo "=============================================="
echo ""
echo "All files removed."
echo "=============================================="
