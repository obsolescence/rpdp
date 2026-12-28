#!/bin/bash
#
# rpdp.sh — remote terminal simulators for a PiDP-10 and an arpanet-zoo
#
# Configuration: /opt/rpdp/rpdp.conf (written by install/install-rpdp.sh)
# Zoo host list: /opt/rpdp/zoo.list (cached; 'rpdp refresh' renews it)
#

RPDP_DIR=${RPDP_DIR:-/opt/rpdp}
BIN=$RPDP_DIR/bin
CONF=$RPDP_DIR/rpdp.conf
ZOOLIST=$RPDP_DIR/zoo.list
STATE=$RPDP_DIR/rpdp.state

pidp10=""
pidp10_user=""
zoo=""
zoo_user=""
zoodir="arpanet-zoo"
if [ -r "$CONF" ]; then . "$CONF"; fi

# ---------------------------------------------------------------------------
# terminal types
# ---------------------------------------------------------------------------

term_name() {
	case $1 in
		vt52)   echo "VT-52" ;;
		tvcon)  echo "Knight TV" ;;
		con)    echo "Teletype 33 (noisy)" ;;
		telcon) echo "Teletype 33 (fast)" ;;
		imlac)  echo "Imlac" ;;
		tek)    echo "Tektronix 4010" ;;
		dp3300) echo "Datapoint 3300" ;;
	esac
}

# the PiDP-10 line a terminal is normally used on
term_p10port() {
	case $1 in
		vt52)       echo 10018 ;;
		con|telcon) echo 1025 ;;
		imlac)      echo 10003 ;;
		tek)        echo 10017 ;;
		dp3300)     echo 10020 ;;
		tvcon)      echo 11100 ;;
	esac
}

# the PiDP-10's login lines: the port is a line, not a terminal type —
# any terminal can be used on any of the serial lines
P10_LINES="1025 10018 10017 10003 10020"

p10_line_label() {
	case $1 in
		1025)  echo "system console" ;;
		10018) echo "serial terminal" ;;
		10017) echo "serial terminal" ;;
		10003) echo "serial terminal" ;;
		10020) echo "serial terminal" ;;
	esac
}

p10_line_note() {
	case $1 in
		1025)  echo "Teletype normally" ;;
		10018) echo "VT-52 normally" ;;
		10017) echo "Tektronix 4010 normally" ;;
		10003) echo "Imlac normally" ;;
		10020) echo "Datapoint 3300 normally" ;;
	esac
}

# ---------------------------------------------------------------------------
# tiny state file: last terminal type and last destination per terminal
# ---------------------------------------------------------------------------

state_get() {
	local l
	l=$(grep -m1 "^$1=" "$STATE" 2>/dev/null) || return 1
	echo "${l#*=}"
}

state_set() {
	local tmp=$STATE.new
	{ grep -v "^$1=" "$STATE" 2>/dev/null; echo "$1=$2"; } > "$tmp" && mv "$tmp" "$STATE"
}

# ---------------------------------------------------------------------------
# the arpanet-zoo host list (cached)
# ---------------------------------------------------------------------------

ZH_NAME=(); ZH_CAGE=(); ZH_TTY=(); ZH_UP=()

zoo_load() {
	local n c t u
	ZH_NAME=(); ZH_CAGE=(); ZH_TTY=(); ZH_UP=()
	[ -r "$ZOOLIST" ] || return 0
	while IFS=$'\t' read -r n c t u; do
		[ -n "$n" ] || continue
		ZH_NAME+=("$n"); ZH_CAGE+=("$c"); ZH_TTY+=("$t"); ZH_UP+=("$u")
	done < "$ZOOLIST"
}

zoo_refresh() {
	if [ -z "$zoo" ]; then
		echo " No arpanet-zoo server is configured (see $CONF)."
		return 1
	fi
	echo " Fetching the host list from $zoo ..."
	local json list n c t up tmp
	json=$(ssh -o ConnectTimeout=10 "$zoo_user@$zoo" "cd $zoodir && ./arpa list --json" 2>/dev/null) || {
		echo " Could not fetch the host list from $zoo (ssh $zoo_user@$zoo)."
		return 1
	}
	list=$(printf '%s' "$json" | python3 -c '
import json, sys
d = json.load(sys.stdin)
for h in d.get("hosts", []):
    if h.get("config") != "active":
        continue
    tty = (h.get("ports") or {}).get("tty") or 0
    print("%s\t%s\t%s" % (h.get("name", "?"), h.get("cage") or "-", tty))
' 2>/dev/null) || { echo " Could not read the host list (arpa list --json)."; return 1; }

	tmp=$ZOOLIST.new
	: > "$tmp"
	while IFS=$'\t' read -r n c t; do
		[ -n "$n" ] || continue
		up=no
		if [ "$t" != 0 ]; then
			timeout 1 bash -c "exec 3<>/dev/tcp/$zoo/$t" 2>/dev/null && up=yes
		fi
		printf '%s\t%s\t%s\t%s\n' "$n" "$c" "$t" "$up" >> "$tmp"
	done <<< "$list"
	mv "$tmp" "$ZOOLIST"
	echo " $(wc -l < "$ZOOLIST") hosts, $(grep -c $'\tyes$' "$ZOOLIST") with a terminal line that answers."
}

zoo_find() {	# name -> index (case-insensitive)
	local want=${1,,} i
	for i in "${!ZH_NAME[@]}"; do
		if [ "${ZH_NAME[$i],,}" = "$want" ]; then echo "$i"; return 0; fi
	done
	return 1
}

# ---------------------------------------------------------------------------
# destination menu for a terminal type
# ---------------------------------------------------------------------------

D_LABEL=(); D_HOST=(); D_PORT=(); D_KIND=(); D_ID=()

add_dest() {
	D_LABEL+=("$1"); D_HOST+=("$2"); D_PORT+=("$3"); D_KIND+=("$4"); D_ID+=("$5")
}

build_dests() {
	local t=$1 p i
	D_LABEL=(); D_HOST=(); D_PORT=(); D_KIND=(); D_ID=()

	if [ -n "$pidp10" ]; then
		if [ "$t" = tvcon ]; then
			add_dest "$(printf '%-12s %-24s %5s' 'PiDP-10' 'Knight TV (tv11)' 11100)" \
				"$pidp10" 11100 tty "p10:11100"
		else
			for p in $P10_LINES; do
				add_dest "$(printf '%-12s %-17s %5s   (%s)' 'PiDP-10' "$(p10_line_label $p)" "$p" "$(p10_line_note $p)")" \
					"$pidp10" "$p" tty "p10:$p"
			done
		fi
	fi

	zoo_load
	if [ "$t" != tvcon ]; then
		for i in "${!ZH_NAME[@]}"; do
			[ "${ZH_UP[$i]}" = yes ] || continue
			add_dest "$(printf '%-12s %-17s %5s' 'arpanet-zoo' "${ZH_NAME[$i]}" "${ZH_TTY[$i]}")" \
				"$zoo" "${ZH_TTY[$i]}" tty "zoo:${ZH_NAME[$i]}"
		done
	fi
}

# choose_dest TYPE — sets DO_HOST, DO_PORT, DO_KIND
choose_dest() {
	local t=$1 def=-1 i id c

	build_dests "$t"
	if [ ${#D_ID[@]} -eq 0 ]; then
		echo
		echo " Nothing to connect to: configure a PiDP-10 and/or an arpanet-zoo"
		echo " server in $CONF (or run the install script again)."
		return 1
	fi

	id=$(state_get "dest_$t") && {
		for i in "${!D_ID[@]}"; do
			[ "${D_ID[$i]}" = "$id" ] && def=$i
		done
	}
	if [ $def -lt 0 ]; then
		id="p10:$(term_p10port "$t")"
		for i in "${!D_ID[@]}"; do
			[ "${D_ID[$i]}" = "$id" ] && def=$i
		done
	fi
	[ $def -lt 0 ] && def=0

	while true; do
		echo
		echo " $(term_name "$t") — connect to:"
		echo
		for i in "${!D_ID[@]}"; do
			if [ $i -eq $def ]; then mark=">"; else mark=" "; fi
			printf '  %s %2d)  %s\n' "$mark" $((i+1)) "${D_LABEL[$i]}"
		done
		echo
		echo "    r) refresh the arpanet-zoo host list"
		echo "    q) quit"
		echo
		read -r -p " Your choice [$((def+1))]: " c || return 1
		case "$c" in
			"") i=$def ;;
			q|Q) return 1 ;;
			r|R) zoo_refresh; continue ;;
			*)
				if [[ "$c" =~ ^[0-9]+$ ]] && [ "$c" -ge 1 ] && [ "$c" -le ${#D_ID[@]} ]; then
					i=$((c-1))
				else
					echo "  ?"
					continue
				fi
				;;
		esac
		break
	done

	DO_HOST=${D_HOST[$i]}; DO_PORT=${D_PORT[$i]}; DO_KIND=${D_KIND[$i]}
	state_set "dest_$t" "${D_ID[$i]}"
	return 0
}

# ---------------------------------------------------------------------------
# launch a terminal simulator
# ---------------------------------------------------------------------------

launch_imlac() {
	local f
	f=$(mktemp "${TMPDIR:-/tmp}/rpdp-imlac-XXXXXX.simh") || return 1
	sed -e "s/@HOST@:@PORT@/$DO_HOST:$DO_PORT/" "$BIN/imlac.simh" > "$f" || return 1
	( cd "$BIN" && nohup "$BIN/imlac" "$f" > /dev/null 2>&1 & )
}

launch() {
	local t=$1
	case $t in
		vt52)   nohup "$BIN/vt52" -B telnet "$DO_HOST" "$DO_PORT" > /dev/null 2>&1 & ;;
		con)    nohup "$BIN/tty33" telnet "$DO_HOST" "$DO_PORT" > /dev/null 2>&1 & ;;
		telcon) nohup "$BIN/tty33" --fast -m telnet "$DO_HOST" "$DO_PORT" > /dev/null 2>&1 & ;;
		tek)    nohup "$BIN/tek4010" -b9600 telnet "$DO_HOST" "$DO_PORT" > /dev/null 2>&1 & ;;
		dp3300) nohup "$BIN/dp3300" -a -B telnet "$DO_HOST" "$DO_PORT" > /dev/null 2>&1 & ;;
		tvcon)  nohup "$BIN/tvcon" -2BS -p "$DO_PORT" "$DO_HOST" > /dev/null 2>&1 & ;;
		imlac)  launch_imlac ;;
	esac
	echo " $(term_name "$t") to $DO_HOST, port $DO_PORT."
	if [ "$t" = imlac ]; then
		echo " (Imlac: after logging in, :TCTYP OIMLAC)"
	fi
}

# ---------------------------------------------------------------------------
# operator consoles (ssh, not a simulator)
# ---------------------------------------------------------------------------

p10_console() {
	if [ -z "$pidp10" ]; then
		echo " No PiDP-10 is configured (see $CONF)."
		return 1
	fi
	local c
	echo
	echo " The PiDP-10 operator console: an ssh session to $pidp10_user@$pidp10"
	echo " that attaches to the PiDP-10's simulator console (screen session pidp10)."
	echo " To leave: press Ctrl-A, then d."
	echo
	if [ "$1" = pause ]; then
		read -r -p " Press Enter to continue (q to cancel): " c || return 1
		case "$c" in q|Q) return 1 ;; esac
	fi
	ssh -t "$pidp10_user@$pidp10" 'pdp'
}

zoo_console() {
	if [ -z "$zoo" ]; then
		echo " No arpanet-zoo server is configured (see $CONF)."
		return 1
	fi
	zoo_load
	local -a names=() idx=()
	local i j c x
	for i in "${!ZH_NAME[@]}"; do
		[ "${ZH_CAGE[$i]}" = external ] && continue
		names+=("${ZH_NAME[$i]}"); idx+=("$i")
	done
	if [ ${#names[@]} -eq 0 ]; then
		echo " No arpanet-zoo hosts in the list - run 'rpdp refresh' first."
		return 1
	fi
	echo
	echo " The arpanet-zoo host console: an ssh session to $zoo that attaches"
	echo " to the simulator console of a zoo host (a tmux session)."
	echo " To leave: press Ctrl-b, then d."
	echo
	read -r -p " Press Enter to see the hosts (q to cancel): " x || return 1
	case "$x" in q|Q) return 1 ;; esac
	echo
	echo " arpanet-zoo host console ($zoo):"
	echo
	for j in "${!names[@]}"; do
		printf '    %d)  %-12s\n' $((j+1)) "${names[$j]}"
	done
	echo
	read -r -p " Your choice: " c || return 1
	if [[ "$c" =~ ^[0-9]+$ ]] && [ "$c" -ge 1 ] && [ "$c" -le ${#names[@]} ]; then
		j=$((c-1))
		ssh -t "$zoo_user@$zoo" "cd $zoodir && ./arpa console ${names[$j]}"
	else
		echo "  ?"
	fi
}

# ---------------------------------------------------------------------------
# a named destination on the command line
# ---------------------------------------------------------------------------

resolve_target() {	# TYPE TOKEN
	local t=$1 tok=$2 i

	case "$tok" in
		p10)
			if [ -z "$pidp10" ]; then echo " No PiDP-10 is configured."; return 1; fi
			DO_HOST=$pidp10; DO_PORT=$(term_p10port "$t"); DO_KIND=tty
			return 0
			;;
		p10:*)
			tok=${tok#p10:}
			if [[ ! "$tok" =~ ^[0-9]+$ ]]; then echo " Bad port: $tok"; return 1; fi
			if [ -z "$pidp10" ]; then echo " No PiDP-10 is configured."; return 1; fi
			DO_HOST=$pidp10; DO_PORT=$tok; DO_KIND=tty
			return 0
			;;
	esac

	if [ "$t" = tvcon ]; then
		echo " The Knight TV (tvcon) only connects to its tv11: use 'rpdp tvcon p10'."
		return 1
	fi

	zoo_load
	if i=$(zoo_find "$tok"); then
		DO_HOST=$zoo; DO_PORT=${ZH_TTY[$i]}; DO_KIND=tty
		[ "${ZH_UP[$i]}" = yes ] || echo " Note: ${ZH_NAME[$i]} did not answer when the list was last refreshed."
		return 0
	fi

	echo " Unknown destination '$tok' (a zoo host name, or p10)."
	return 1
}

# ---------------------------------------------------------------------------
# menus and command line
# ---------------------------------------------------------------------------

usage() {
	cat << 'EOF'
rpdp — remote terminal simulators for a PiDP-10 and an arpanet-zoo

  rpdp                         menu: pick a terminal, then a host
  rpdp vt52                    a VT-52: menu of hosts
  rpdp vt52 mit-dms            straight to a host on the arpanet-zoo server
  rpdp vt52 p10                straight to the line for it on the PiDP-10
  rpdp vt52 p10:10018          ... on a chosen line (port) of the PiDP-10
  rpdp refresh                 refresh the list of arpanet-zoo hosts
  rpdp help

terminals: vt52  tvcon  con  telcon  imlac  tek  dp3300
  (con and telcon are the Teletype 33: noisy and fast)
EOF
}

menu_main() {
	local c def last
	while true; do
		echo
		echo " RPDP — remote terminal simulators"
		echo
		echo "   1)  VT-52"
		echo "   2)  Knight TV"
		echo "   3)  Teletype 33 (noisy)"
		echo "   4)  Teletype 33 (fast)"
		echo "   5)  Imlac"
		echo "   6)  Tektronix 4010"
		echo "   7)  Datapoint 3300"
		[ -n "$pidp10" ] && echo "   8)  PiDP-10 operator console  (ssh $pidp10_user@$pidp10)"
		[ -n "$zoo" ] && echo "   9)  arpanet-zoo host console  (ssh $zoo_user@$zoo)"
		echo "   r)  refresh the arpanet-zoo host list"
		echo "   q)  quit"
		echo

		def=""
		case "$(state_get lasttype 2>/dev/null)" in
			vt52) def=1 ;; tvcon) def=2 ;; con) def=3 ;; telcon) def=4 ;;
			imlac) def=5 ;; tek) def=6 ;; dp3300) def=7 ;;
		esac
		read -r -p " Your choice${def:+ [$def]}: " c || exit 0
		[ -z "$c" ] && c=$def

		case "$c" in
			1) state_set lasttype vt52;   choose_dest vt52   && launch vt52 ;;
			2) state_set lasttype tvcon;  choose_dest tvcon  && launch tvcon ;;
			3) state_set lasttype con;    choose_dest con    && launch con ;;
			4) state_set lasttype telcon; choose_dest telcon && launch telcon ;;
			5) state_set lasttype imlac;  choose_dest imlac  && launch imlac ;;
			6) state_set lasttype tek;    choose_dest tek    && launch tek ;;
			7) state_set lasttype dp3300; choose_dest dp3300 && launch dp3300 ;;
			8) p10_console pause ;;
			9) zoo_console ;;
			r|R) zoo_refresh ;;
			q|Q) exit 0 ;;
			*) echo "  ?" ;;
		esac
	done
}

case "${1:-}" in
	"")        menu_main ;;
	refresh)   zoo_refresh ;;
	help|--help|-h|"?") usage ;;
	console)   shift
		if [ $# -eq 0 ]; then
			p10_console
		else
			zoo_load
			if i=$(zoo_find "$1"); then
				ssh -t "$zoo_user@$zoo" "cd $zoodir && ./arpa console ${ZH_NAME[$i]}"
			else
				echo " Unknown arpanet-zoo host: $1"
				exit 1
			fi
		fi
		;;
	vt52|tvcon|con|telcon|imlac|tek|dp3300)
		t=$1; shift
		if [ $# -eq 0 ]; then
			choose_dest "$t" && launch "$t"
		else
			resolve_target "$t" "$1" && launch "$t"
		fi
		;;
	*) usage ;;
esac
