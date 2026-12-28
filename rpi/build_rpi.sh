#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HOST_ARCH="$(uname -m)"
PKG_ARCH="${OPENSDR_PKG_ARCH:-}"
if [ -z "$PKG_ARCH" ]; then
    case "$HOST_ARCH" in
        aarch64|arm64) PKG_ARCH="arm64" ;;
        armv7*|armhf|arm*) PKG_ARCH="armhf" ;;
        *) PKG_ARCH="$HOST_ARCH" ;;
    esac
fi

BUILD_DIR="${OPENSDR_BUILD_DIR:-$REPO_DIR/build-rpi-${PKG_ARCH}}"
DIST_DIR="${OPENSDR_DIST_DIR:-$REPO_DIR/dist-rpi-${PKG_ARCH}}"
OUT_TAR="${OPENSDR_OUT_TAR:-$REPO_DIR/OpenSDR-rpi-${PKG_ARCH}.tar.gz}"
JOBS="$(nproc 2>/dev/null || echo 4)"
STRIP_BIN="${CROSS_STRIP:-strip}"

echo "============================================================"
echo "  OpenSDR Raspberry Pi Build (${PKG_ARCH})"
echo "  Source: $REPO_DIR"
echo "  Build:  $BUILD_DIR"
echo "  Output: $OUT_TAR"
echo "============================================================"

CMAKE_EXTRA_ARGS=()
if [ -n "${CMAKE_TOOLCHAIN_FILE:-}" ]; then
    CMAKE_EXTRA_ARGS+=("-DCMAKE_TOOLCHAIN_FILE=${CMAKE_TOOLCHAIN_FILE}")
fi
if [ -n "${SDRPLAY_INC_DIR:-}" ]; then
    CMAKE_EXTRA_ARGS+=("-DSDRPLAY_INC_DIR=${SDRPLAY_INC_DIR}")
fi

cmake -S "$REPO_DIR" -B "$BUILD_DIR" \
    -DNATIVE_HARNESS=ON \
    -DOPENSDR_RPI=ON \
    -DOPENSDR_BUILD_TESTS=OFF \
    -DCMAKE_BUILD_TYPE=Release \
    "${CMAKE_EXTRA_ARGS[@]}"

cmake --build "$BUILD_DIR" --target websdr.bin --parallel "$JOBS"
if cmake --build "$BUILD_DIR" --target acarsdec --parallel "$JOBS" 2>/dev/null; then
    HAVE_ACARS=1
else
    HAVE_ACARS=0
fi

echo ""
echo "[OpenSDR-RPi] Packaging clean release into $DIST_DIR ..."
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR/config/samples"

cp "$BUILD_DIR/websdr.bin" "$DIST_DIR/websdr.bin"
chmod +x "$DIST_DIR/websdr.bin"
if command -v "$STRIP_BIN" >/dev/null 2>&1; then
    "$STRIP_BIN" --strip-unneeded "$DIST_DIR/websdr.bin" || true
fi

if [ "$HAVE_ACARS" -eq 1 ] && [ -f "$BUILD_DIR/acarsdec" ]; then
    cp "$BUILD_DIR/acarsdec" "$DIST_DIR/acarsdec"
    chmod +x "$DIST_DIR/acarsdec"
    if command -v "$STRIP_BIN" >/dev/null 2>&1; then
        "$STRIP_BIN" --strip-unneeded "$DIST_DIR/acarsdec" || true
    fi
fi

# Factory-clean config from unix_env/kiwi.config
for f in "$REPO_DIR"/unix_env/kiwi.config/*; do
    [ -f "$f" ] || continue
    base="$(basename "$f")"
    dest="${base#dist.}"
    cp "$f" "$DIST_DIR/config/$dest"
done
if [ -d "$REPO_DIR/unix_env/kiwi.config/samples" ]; then
    cp -rL "$REPO_DIR/unix_env/kiwi.config/samples/." "$DIST_DIR/config/samples/" 2>/dev/null || true
fi

# RPi launcher, config template, FX3 firmware, udev rules, systemd unit, README
cp "$REPO_DIR/rpi/run_opensdr.sh" "$DIST_DIR/run_opensdr.sh"
chmod +x "$DIST_DIR/run_opensdr.sh"
cp "$REPO_DIR/rpi/99-opensdr.rules" "$DIST_DIR/99-opensdr.rules"
cp "$REPO_DIR/rpi/opensdr.service" "$DIST_DIR/opensdr.service"
cp "$REPO_DIR/rpi/opensdr.conf.example" "$DIST_DIR/opensdr.conf"
cp "$REPO_DIR/rpi/opensdr.conf.example" "$DIST_DIR/opensdr.conf.example"
if [ -f "$REPO_DIR/rpi/SDDC_FX3.img" ]; then
    cp "$REPO_DIR/rpi/SDDC_FX3.img" "$DIST_DIR/SDDC_FX3.img"
fi
cp "$REPO_DIR/README.md" "$DIST_DIR/README.md"

sed -i 's/\r$//' "$DIST_DIR/run_opensdr.sh" "$DIST_DIR/opensdr.conf" "$DIST_DIR/opensdr.conf.example" \
    "$DIST_DIR/99-opensdr.rules" "$DIST_DIR/opensdr.service"

tar -C "$DIST_DIR" -czf "$OUT_TAR" .
ls -lh "$OUT_TAR"
echo "[OK] Built $OUT_TAR"
