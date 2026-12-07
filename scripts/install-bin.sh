#!/bin/sh
# Install TOFV from an unpacked release tarball (path 3 in README.md).
#
# Same result as scripts/install.sh, without the build step: the binaries are
# already here.
#
#   ./install-bin.sh                  everything: the root helper, the binaries, the launcher
#   ./install-bin.sh --user           the launcher, icons and autostart only — no sudo.
#                                     For an installer that already placed the binaries in
#                                     ~/.local/bin (Ora): this must not write over its links.
#   ./install-bin.sh --helper         the root part only: tofv-helper, pinentry-tofv and the
#                                     polkit rule (sudo). Once, and after each update.
#   ./install-bin.sh --remove-helper  remove that root part (sudo).
#   ./install-bin.sh --remove-user    remove the launcher, icons and autostart.
#
# TOFV is only a wrapper — openfortivpn, pppd, a Secret Service keyring and
# polkit still have to come from your distribution. `tofv doctor` says which
# are missing and prints the command for your distro.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
APP_ID=dev.tofv
LIBEXEC="${TOFV_LIBEXEC:-/usr/local/libexec}"
POLICY_DEST=/usr/share/polkit-1/actions/${APP_ID}.policy
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
HICOLOR="$DATA/icons/hicolor"
APPS="$DATA/applications"
BINDIR="$HOME/.local/bin"
AUTOSTART="${XDG_CONFIG_HOME:-$HOME/.config}/autostart"

MODE=all
case "${1:-}" in
    "") ;;
    --user) MODE=user ;;
    --helper) MODE=helper ;;
    --remove-helper) MODE=remove-helper ;;
    --remove-user) MODE=remove-user ;;
    -h|--help) sed -n '2,/^set -eu/p' "$0" | sed '$d; s/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 2 ;;
esac

need() {
    for f in "$@"; do
        [ -e "$ROOT/$f" ] || { echo "missing $f — is this a complete tarball?" >&2; exit 1; }
    done
}

# --- root: the helper and its polkit rule -------------------------------
# The only privileged part. Copied root-owned out of this folder: polkit must
# never run a helper from a directory the user can write to.
install_helper() {
    need tofv-helper pinentry-tofv dev.tofv.policy.in
    echo "==> helper + polkit (sudo)"
    sudo install -D -m 755 "$ROOT/tofv-helper" "$LIBEXEC/tofv-helper"
    sudo install -D -m 755 "$ROOT/pinentry-tofv" "$LIBEXEC/pinentry-tofv"
    sed "s|@LIBEXEC@|$LIBEXEC|g" "$ROOT/dev.tofv.policy.in" \
        | sudo install -D -m 644 /dev/stdin "$POLICY_DEST"
}

remove_helper() {
    echo "==> removing helper + polkit (sudo)"
    sudo rm -f "$LIBEXEC/tofv-helper" "$LIBEXEC/pinentry-tofv" "$POLICY_DEST"
}

# --- user: the binaries --------------------------------------------------
install_binaries() {
    need tofv-app tofv
    mkdir -p "$BINDIR"
    install -m 755 "$ROOT/tofv-app" "$BINDIR/tofv-app"
    install -m 755 "$ROOT/tofv" "$BINDIR/tofv"
}

# --- user: launcher, icons, autostart ------------------------------------
# Points at $BINDIR/tofv-app, wherever that came from: a copy made above, or
# the link an installer keeps current across updates.
install_launcher() {
    need dev.tofv.desktop
    echo "==> user launcher"
    mkdir -p "$APPS" "$AUTOSTART"

    for size in 32 64 128 256 512; do
        src="$ROOT/icons/mark-${size}.png"
        [ -f "$src" ] || continue
        dest="$HICOLOR/${size}x${size}/apps/${APP_ID}.png"
        mkdir -p "$(dirname "$dest")"
        install -m 644 "$src" "$dest"
        ln -sfn "${APP_ID}.png" "$HICOLOR/${size}x${size}/apps/tofv-app.png"
    done

    APP_BIN="$BINDIR/tofv-app"
    sed -e "s|@TRYEXEC@|$APP_BIN|" -e "s|@EXEC@|$APP_BIN|" \
        "$ROOT/dev.tofv.desktop" > "$APPS/${APP_ID}.desktop"
    sed "s|^StartupWMClass=.*|StartupWMClass=tofv-app|" "$APPS/${APP_ID}.desktop" \
        > "$APPS/tofv-app.desktop"
    chmod 644 "$APPS/${APP_ID}.desktop" "$APPS/tofv-app.desktop"

    {
        sed -e "s|@TRYEXEC@|$APP_BIN|" -e "s|@EXEC@|$APP_BIN --tray|" \
            "$ROOT/dev.tofv.desktop"
        echo "Hidden=false"
        echo "X-GNOME-Autostart-enabled=true"
    } > "$AUTOSTART/${APP_ID}.desktop"
    chmod 644 "$AUTOSTART/${APP_ID}.desktop"

    command -v gtk-update-icon-cache >/dev/null 2>&1 && \
        gtk-update-icon-cache -f -t "$HICOLOR" 2>/dev/null || true
    command -v update-desktop-database >/dev/null 2>&1 && \
        update-desktop-database "$APPS" 2>/dev/null || true
    command -v kbuildsycoca6 >/dev/null 2>&1 && kbuildsycoca6 >/dev/null 2>&1 || true
}

remove_launcher() {
    echo "==> removing the launcher, icons and autostart"
    rm -f "$APPS/${APP_ID}.desktop" "$APPS/tofv-app.desktop" "$AUTOSTART/${APP_ID}.desktop"
    for size in 32 64 128 256 512; do
        rm -f "$HICOLOR/${size}x${size}/apps/${APP_ID}.png" \
            "$HICOLOR/${size}x${size}/apps/tofv-app.png"
    done
    command -v update-desktop-database >/dev/null 2>&1 && \
        update-desktop-database "$APPS" 2>/dev/null || true
}

case "$MODE" in
    all) install_helper; install_binaries; install_launcher ;;
    user) install_launcher ;;
    helper) install_helper ;;
    remove-helper) remove_helper; exit 0 ;;
    remove-user) remove_launcher; exit 0 ;;
esac

echo
# The copy this script sits beside, so a --user run reports on the binary just installed.
"$ROOT/tofv" doctor || true
if [ "$MODE" = user ]; then
    echo
    echo "Connect needs the root helper. Once, and after each update:"
    echo "  $ROOT/install-bin.sh --helper"
fi
echo
echo "Run: tofv-app        (or double-click TOFV in your applications menu)"
