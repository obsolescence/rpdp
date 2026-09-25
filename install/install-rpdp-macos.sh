#!/bin/bash
#
# install script for PiDP-10 rpdp remote terminals, macOS version
#
# Unlike the Linux script this one needs no root: the terminals are built
# and installed inside this checkout, and the only thing placed outside it
# is a symlink named 'rpdp' on your PATH.  Re-running it and answering 'n'
# leaves things unchanged, so it will not undo anything already installed.
#

set -u

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
BIN="$REPO/bin"
FONT_URL=https://raw.githubusercontent.com/obsolescence/pidp10/master/install/TELETYPE1945-1985.ttf

if [ "$(uname -s)" != "Darwin" ]; then
    echo "This is the macOS installer; on Linux run $HERE/install-rpdp.sh" >&2
    exit 1
fi

if [ "$(whoami)" = "root" ]; then
    echo "script must NOT be run as root" >&2
    exit 1
fi

cat <<EOF

PiDP-10 rpdp install script (macOS)
===================================

INSTALL TERMINAL SIMULATORS FOR REMOTE PiDP-10 CONNECTIONS

This script does not need root and does not touch /opt or /usr.
The terminals are built from source into
    $BIN
and the only thing placed outside that directory is, if you allow it,
a symlink named 'rpdp' on your PATH.

Re-running the script and answering 'n' to questions will leave those
things unchanged. So it will *not* undo anything already installed.

EOF

# ---------------------------
# What the terminals need
# ---------------------------
echo "Checking dependencies..."
if command -v cc >/dev/null 2>&1; then
    echo "  ok   command line tools"
else
    echo "  !!   no compiler. Run:  xcode-select --install"
fi
if command -v sdl2-config >/dev/null 2>&1; then
    echo "  ok   SDL2 $(sdl2-config --version)"
else
    echo "  !!   SDL2 missing; every terminal needs it. Run:  brew install sdl2"
fi
if [ -d /opt/X11 ]; then
    echo "  ok   XQuartz"
else
    echo "  --   XQuartz missing; only 'rpdp con' needs it. See https://www.xquartz.org"
fi
if pkg-config --exists gtk+-3.0 2>/dev/null; then
    echo "  ok   GTK3"
else
    echo "  --   GTK3 missing; only 'rpdp tek' needs it. Run:  brew install gtk+3"
fi
if command -v telnet >/dev/null 2>&1; then
    echo "  ok   telnet"
else
    echo "  ok   no telnet, the bundled rtelnet will be used instead"
fi
echo

# ---------------------------
# Build the terminal simulators
# ---------------------------
read -p "Build the terminal simulators? (the first run takes a few minutes) " yn
case $yn in
    [Yy]* )
        "$REPO/build-macos/build.sh" || exit 1
        ;;
    [Nn]* ) ;;
    * ) echo "Please answer yes or no.";;
esac
echo

if [ ! -x "$BIN/rpdp.sh" ]; then
    echo "Nothing is installed in $BIN yet -- run build-macos/build.sh first." >&2
    exit 1
fi

# ---------------------------
# Teletype sound samples
# ---------------------------
read -p "Copy the Teletype sound samples into bin? " yn
case $yn in
    [Yy]* )
        rm -rf "$BIN/sounds"
        cp -R "$REPO/install/dependencies/sounds" "$BIN/sounds"
        echo "...Done."
        ;;
    [Nn]* ) ;;
    * ) echo "Please answer yes or no.";;
esac
echo

# ---------------------------
# The font the noisy Teletype uses
# ---------------------------
read -p "Install the TELETYPE 1945-1985 font, used by 'rpdp con'? " yn
case $yn in
    [Yy]* )
        mkdir -p "$HOME/Library/Fonts"
        if [ -f "$HOME/Library/Fonts/TELETYPE1945-1985.ttf" ]; then
            echo "...already installed."
        elif curl -fsSL -o "$HOME/Library/Fonts/TELETYPE1945-1985.ttf" "$FONT_URL"; then
            echo "...Done. (E. V. Norat II, free for personal/non-commercial use)"
        else
            rm -f "$HOME/Library/Fonts/TELETYPE1945-1985.ttf"
            echo "...could not download it; 'rpdp con' falls back to another monospace font."
        fi
        ;;
    [Nn]* ) ;;
    * ) echo "Please answer yes or no.";;
esac
echo

# ---------------------------
# Put the rpdp command on the PATH
# ---------------------------
read -p "Put the rpdp command on your PATH? " yn
case $yn in
    [Yy]* )
        target=""
        for d in /usr/local/bin "$HOME/.local/bin" "$HOME/bin"; do
            if [ -d "$d" ] && [ -w "$d" ]; then target="$d"; break; fi
        done
        if [ -z "$target" ]; then
            target="$HOME/.local/bin"
            mkdir -p "$target"
        fi
        ln -sf "$BIN/rpdp.sh" "$target/rpdp"
        echo "...linked $target/rpdp"
        case ":$PATH:" in
            *":$target:"*) ;;
            *)
                echo
                echo "    $target is not on your PATH. Add this line to ~/.zshrc:"
                echo "        export PATH=\"$target:\$PATH\""
                ;;
        esac
        echo "...Done."
        ;;
    [Nn]* ) ;;
    * ) echo "Please answer yes or no.";;
esac
echo

# ---------------------------
# Hostname and user name of the PiDP-10
# ---------------------------
read -p "Modify config files with correct hostname and user name? " yn
case $yn in
    [Yy]* )
        while true; do
            echo
            echo ----------------------------------------------------
            echo Do not forget to add .local to the hostname if you
            echo connect to a PiDP-10 that is on the same network.
            echo ----------------------------------------------------
            read -p "Hostname of the PiDP-10? " hostnm
            read -p "User name on the PiDP-10? " usernm
            echo "OK. Host name is $hostnm and user name is $usernm"
            echo ----------------------------------------------------
            read -p "Correct? (y/n) " ynnm
            if [[ "$ynnm" == "Y" || "$ynnm" == "y" ]]; then
                if [[ "$hostnm" != *"."* ]]; then
                    hostnm="$hostnm.local"
                fi
                # BSD sed needs an explicit (empty) suffix for -i.
                sed -i '' "s/^pidpremote=.*/pidpremote=\"$hostnm\"/" "$BIN/rpdp.sh"
                sed -i '' "s/^piuser=.*/piuser=\"$usernm\"/" "$BIN/rpdp.sh"
                sed -i '' "s|connect=[^:]*:10003|connect=$hostnm:10003|" "$BIN/imlac.simh"
                break
            fi
        done
        echo "...Done."
        ;;
    [Nn]* ) ;;
    * ) echo "Please answer yes or no." ;;
esac

cat <<EOF

...Done.

Configured PiDP-10: $(sed -n 's/^piuser="\(.*\)"/\1/p' "$BIN/rpdp.sh")@$(sed -n 's/^pidpremote="\(.*\)"/\1/p' "$BIN/rpdp.sh")

Try it with:
    rpdp tvcon     Knight TV terminal
    rpdp vt52      DEC VT-52 terminal
    rpdp con       noisy Teletype console (starts XQuartz)
    rpdp           ssh into the PiDP-10 and attach to the running simulation

Press F11 for full-screen mode. README-macos.md has the full list.
EOF
