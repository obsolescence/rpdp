#!/bin/bash
#
# rpdp - remote terminals for the PiDP-10, macOS version.
#
# Same commands as the Linux rpdp and as pdp on the PiDP-10 itself.
# Unlike the Linux version this script finds its own directory rather than
# assuming /opt/rpdp, so the whole thing can live under $HOME and install
# without root.


# EDIT THE LINE BELOW TO MATCH THE NAME OF YOUR PIDP-10, (adding .local)
pidpremote="pidp10.local"
# EDIT THE LINE BELOW TO MATCH THE USER NAME ON YOUR PIDP-10
piuser="pi"
# ----------------------------------------------------------------------

# Find the directory holding the simulators.  'rpdp' on the PATH is a
# symlink to this script, so follow the link rather than trusting $0.
# (BSD readlink has no -f on older macOS, hence the loop.)
resolve_dir() {
	local src="$1" dir
	while [ -L "$src" ]; do
		dir="$(cd -P -- "$(dirname -- "$src")" && pwd)"
		src="$(readlink -- "$src")"
		case "$src" in /*) ;; *) src="$dir/$src" ;; esac
	done
	(cd -P -- "$(dirname -- "$src")" && pwd)
}

BIN="$(resolve_dir "${BASH_SOURCE[0]}")"

# sty looks here for the Teletype sound samples.
export RPDP_SOUNDS="${RPDP_SOUNDS:-$BIN/sounds}"

die() { echo "rpdp: $*" >&2; exit 1; }

# The simulators are handed a telnet client to run inside their terminal.
# macOS has not shipped one since High Sierra; prefer a real telnet if the
# user has installed one (brew install telnet), else use our own.
TELNET=""
use_telnet() {
	TELNET="$(command -v telnet 2>/dev/null)"
	[ -n "$TELNET" ] && return 0
	[ -x "$BIN/rtelnet" ] && { TELNET="$BIN/rtelnet"; return 0; }
	die "no telnet client found; run brew install telnet, or build rtelnet with build-macos/build.sh"
}

need() {
	[ -x "$BIN/$1" ] || die "$1 was not built -- run build-macos/build.sh $1 and install again"
}

# sty is an X11 program, so XQuartz has to be running and DISPLAY has to
# point at it.  XQuartz publishes its socket through launchd.
start_x11() {
	local i
	[ -n "${DISPLAY:-}" ] && return 0
	[ -d /Applications/Utilities/XQuartz.app ] || [ -d /opt/X11 ] ||
		die "XQuartz is not installed -- see https://www.xquartz.org"
	DISPLAY="$(launchctl getenv DISPLAY 2>/dev/null)"
	if [ -z "$DISPLAY" ]; then
		echo "starting XQuartz..."
		open -a XQuartz
		for i in $(seq 1 40); do
			DISPLAY="$(launchctl getenv DISPLAY 2>/dev/null)"
			[ -n "$DISPLAY" ] && break
			sleep 0.5
		done
	fi
	[ -n "$DISPLAY" ] || die "XQuartz did not start (DISPLAY is still unset)"
	export DISPLAY
}

# Run a command in a new Terminal.app window.  The arguments are shell
# quoted for the shell Terminal starts, then quoted again for AppleScript.
open_terminal() {
	local cmd escaped
	cmd="$(printf '%q ' "$@")"
	escaped="$(printf '%s' "$cmd" | sed 's/\\/\\\\/g; s/"/\\"/g')"
	/usr/bin/osascript >/dev/null <<-EOF
		tell application "Terminal"
			activate
			do script "$escaped"
		end tell
	EOF
}

echo "remote connection to $pidpremote"

if [ $# -eq 0 ]; then
	echo "ssh into $pidpremote. Assumes the PDP-10 simulation is indeed running."
	echo "opening virtual screen terminal, Ctrl-A d to leave."
	ssh -t "$piuser@$pidpremote" 'pdp'
	exit $?
fi

case $1 in
con)
	need sty
	use_telnet
	start_x11
	nohup "$BIN/sty" -e "$TELNET" "$pidpremote" 1025 > /dev/null 2>&1 &
	;;
telcon)
	use_telnet
	open_terminal "$TELNET" "$pidpremote" 1025
	;;
vt52)
	need vt52
	use_telnet
	nohup "$BIN/vt52" -B "$TELNET" "$pidpremote" 10018 > /dev/null 2>&1 &
	;;
vt05)
	need vt05
	use_telnet
	nohup "$BIN/vt05" -B "$TELNET" "$pidpremote" 10018 > /dev/null 2>&1 &
	;;
tvcon)
	need tvcon
	nohup "$BIN/tvcon" -2BS "$pidpremote" > /dev/null 2>&1 &
	;;
imlac)
	need imlac
	echo "ITS tip: don't forget to enter :tctyp oimlac after logging in"
	cd "$BIN" || exit 1
	nohup "$BIN/imlac" "$BIN/imlac.simh" > /dev/null 2>&1 &
	;;
tek)
	need tek4010
	use_telnet
	nohup "$BIN/tek4010" -b9600 "$TELNET" "$pidpremote" 10017 > /dev/null 2>&1 &
	;;
dp3300)
	need dp3300
	use_telnet
	nohup "$BIN/dp3300" -a -B "$TELNET" "$pidpremote" 10020 > /dev/null 2>&1 &
	;;
*)
	echo "rpdp for remote PiDP-10. Options are:"
	echo "  [con telcon vt52 vt05 tvcon imlac tek dp3300]"
	echo "when run without options,"
	echo "  rpdp brings you into simh - Ctrl-A d to leave"
	echo
	echo "edit rpdp.sh to change hostname and username"
	echo "for your PiDP-10, or run install-rpdp-macos.sh"
	;;
esac
