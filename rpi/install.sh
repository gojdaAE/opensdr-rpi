#!/usr/bin/env bash
set -euo pipefail

# ============================================================
#  OpenSDR Raspberry Pi One-Line Installer
#  Supports: Raspberry Pi 2 Model B (armhf), Pi 3, Zero 2 W, Pi 4, Pi 5 (armhf & arm64)
#  Usage:
#    curl -sSL https://raw.githubusercontent.com/gojdaAE/opensdr-rpi/main/rpi/install.sh | bash
# ============================================================

REPO="gojdaAE/opensdr-rpi"
INSTALL_DIR="/opt/opensdr"
HOST_ARCH="$(uname -m)"

case "$HOST_ARCH" in
    aarch64|arm64)
        PKG_ARCH="arm64"
        ;;
    armv7l|armv7*|armhf)
        PKG_ARCH="armhf"
        ;;
    armv6l)
        echo "[ERROR] Raspberry Pi 1 / Zero (ARMv6 without NEON) is not supported. Minimum: Raspberry Pi 2 Model B (ARMv7)."
        exit 1
        ;;
    *)
        echo "[ERROR] Unsupported architecture: $HOST_ARCH (expected aarch64 or armv7l)."
        echo "        For PC x86_64 Linux/Windows, use https://github.com/gojdaAE/opensdr"
        exit 1
        ;;
esac

PI_MODEL="Unknown Raspberry Pi"
if [ -r /proc/device-tree/model ]; then
    PI_MODEL="$(tr -d '\0' < /proc/device-tree/model)"
fi

echo "============================================================"
echo "  OpenSDR Installer for Raspberry Pi"
echo "  Device:       $PI_MODEL"
echo "  Architecture: $HOST_ARCH -> OpenSDR-rpi-${PKG_ARCH}.tar.gz"
echo "  Install dir:  $INSTALL_DIR"
echo "============================================================"

# 1. Install runtime libraries
echo "[1/5] Installing runtime dependencies..."
sudo apt-get update
sudo apt-get install -y --no-install-recommends \
    ca-certificates curl \
    libfftw3-single3 libcurl4 libfdk-aac2 zlib1g \
    libsqlite3-0 libusb-1.0-0 librtlsdr0 libatomic1

# libconfig++ package name varies across Bullseye (9v5) vs Bookworm/Trixie (9v5/11)
sudo apt-get install -y libconfig++9v5 2>/dev/null \
    || sudo apt-get install -y libconfig++11 2>/dev/null \
    || sudo apt-get install -y libconfig++-dev

# 2. Download latest release archive
ASSET="OpenSDR-rpi-${PKG_ARCH}.tar.gz"
URL="https://github.com/${REPO}/releases/latest/download/${ASSET}"
TMP_TAR="/tmp/${ASSET}"
echo "[2/5] Downloading ${URL}..."
curl -fL --progress-bar "$URL" -o "$TMP_TAR"

# 3. Extract preserving existing config & opensdr.conf on upgrade
echo "[3/5] Installing into ${INSTALL_DIR}..."
sudo systemctl stop opensdr 2>/dev/null || true
sudo mkdir -p "$INSTALL_DIR"
HAD_CONF=0
if [ -f "$INSTALL_DIR/opensdr.conf" ]; then
    HAD_CONF=1
    sudo cp "$INSTALL_DIR/opensdr.conf" /tmp/opensdr.conf.bak
fi
if [ -d "$INSTALL_DIR/config" ]; then
    sudo cp -a "$INSTALL_DIR/config" /tmp/opensdr_cfg.bak
fi

sudo tar -xzf "$TMP_TAR" -C "$INSTALL_DIR"
rm -f "$TMP_TAR"

if [ -d /tmp/opensdr_cfg.bak ]; then
    sudo cp -an /tmp/opensdr_cfg.bak/. "$INSTALL_DIR/config/" 2>/dev/null || true
    sudo rm -rf /tmp/opensdr_cfg.bak
fi

if [ "$HAD_CONF" -eq 1 ]; then
    sudo mv /tmp/opensdr.conf.bak "$INSTALL_DIR/opensdr.conf"
    echo "       Preserved existing opensdr.conf"
else
    # Auto-tune defaults by detected Pi model
    REC_SR="2048000"
    REC_CH="8"
    REC_THR="2"
    if echo "$PI_MODEL" | grep -qi "Pi 5"; then
        REC_SR="6000000"; REC_CH="16"; REC_THR="3"
    elif echo "$PI_MODEL" | grep -qi "Pi 4"; then
        REC_SR="2048000"; REC_CH="16"; REC_THR="2"
    elif echo "$PI_MODEL" | grep -qi "Pi 2"; then
        REC_SR="1024000"; REC_CH="6"; REC_THR="2"
    fi
    sudo sed -i "s/^SOFT_IQ_SR=.*/SOFT_IQ_SR=${REC_SR}                # Auto-tuned for ${PI_MODEL}/" "$INSTALL_DIR/opensdr.conf"
    sudo sed -i "s/^SOFT_IQ_RX_CHANS=.*/SOFT_IQ_RX_CHANS=${REC_CH}                # Auto-tuned for ${PI_MODEL}/" "$INSTALL_DIR/opensdr.conf"
    sudo sed -i "s/^SOFT_IQ_WF_CHANS=.*/SOFT_IQ_WF_CHANS=${REC_CH}                # Auto-tuned for ${PI_MODEL}/" "$INSTALL_DIR/opensdr.conf"
    sudo sed -i "s/^SOFT_WF_FFT_THREADS=.*/SOFT_WF_FFT_THREADS=${REC_THR}/" "$INSTALL_DIR/opensdr.conf"
    echo "       Auto-tuned opensdr.conf for ${PI_MODEL} (SR=${REC_SR} Hz, CH=${REC_CH})"
fi

sudo chmod +x "$INSTALL_DIR/websdr.bin" "$INSTALL_DIR/run_opensdr.sh"
[ -f "$INSTALL_DIR/acarsdec" ] && sudo chmod +x "$INSTALL_DIR/acarsdec"

# 4. Install USB udev rules & RTL-SDR DVB blacklist
echo "[4/5] Configuring USB permissions (udev + RTL-SDR blacklist)..."
sudo cp "$INSTALL_DIR/99-opensdr.rules" /etc/udev/rules.d/
sudo udevadm control --reload-rules
sudo udevadm trigger
if [ ! -f /etc/modprobe.d/blacklist-rtlsdr.conf ]; then
    printf "blacklist dvb_usb_rtl28xxu\nblacklist rtl2832\nblacklist rtl2830\n" | sudo tee /etc/modprobe.d/blacklist-rtlsdr.conf >/dev/null
    sudo modprobe -r dvb_usb_rtl28xxu 2>/dev/null || true
fi
sudo usermod -aG plugdev "${USER:-pi}" 2>/dev/null || true

# 5. Install and start systemd service
echo "[5/5] Enabling systemd service..."
sudo cp "$INSTALL_DIR/opensdr.service" /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable --now opensdr

IP_ADDR="$(hostname -I 2>/dev/null | awk '{print $1}')"
IP_ADDR="${IP_ADDR:-127.0.0.1}"

echo ""
echo "============================================================"
echo "  OpenSDR installed and running!"
echo "  Web UI:  http://${IP_ADDR}:8073/"
echo "  Admin:   http://${IP_ADDR}:8073/admin"
echo "  Config:  ${INSTALL_DIR}/opensdr.conf"
echo "  Logs:    sudo journalctl -u opensdr -f"
echo "============================================================"
echo "Notes:"
echo "  - If using SDRplay, install SDRplay API v3 for Linux (${PKG_ARCH}) from sdrplay.com/api and run: sudo systemctl restart opensdr"
echo "  - If USB dongle was already plugged in, unplug and re-plug it once so udev rules apply."
