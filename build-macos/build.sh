#!/bin/bash
#
# Build the rpdp terminal simulators for macOS.
#
# store-intel and store-pi64 hold Linux executables, and none of the
# upstream projects publish macOS builds, so the Mac builds from source.
# The simulators live in half a dozen repositories; this fetches them,
# applies the few changes macOS needs, builds them, and puts the results
# in ../bin -- the same directory the Linux installer fills.
#
# Nothing here needs root and nothing is written outside this repository.
#
#   ./build.sh              build everything that can be built
#   ./build.sh vt52 tvcon   build only the named simulators
#   ./build.sh clean        throw away the work directory
#
# install-rpdp-macos.sh runs this for you; run it directly to rebuild a
# single simulator after installing a missing dependency.
#

set -u

HERE="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
WORK="$HERE/work"
SRC="$WORK/src"
PREFIX="$WORK/prefix"
BINDIR="$REPO/bin"

# Upstream sources, pinned to the commits this port was tested against.
# Set RPDP_PIN=0 to build against the current default branches instead.
VT05_URL=https://github.com/obsolescence/vt05
VT05_REF=934fe8898bd656749b323abbdab62939148cfe3e
PDP11_URL=https://github.com/aap/pdp11
PDP11_REF=5b5b734f9b574cc3257670595eee6be084f2c8aa
TEK_URL=https://github.com/rricharz/tek4010
TEK_REF=61537097a590ce14cbc30dac401109efb2806c10
SIMH_URL=https://github.com/open-simh/simh
SIMH_REF=87eb7d5e96f9ce0ee6ac183e20160e5c486b0712
SDLNET_URL=https://github.com/libsdl-org/SDL_net
SDLNET_REF=beeaee97ecc44868456b25fe560f28b449689324
SDLMIX_URL=https://github.com/libsdl-org/SDL_mixer
SDLMIX_REF=34370d92840d5aa32b4369dc56c6735ef7adf1a8
# sty is a fork of suckless st that lives inside the (very large) PiDP-10
# repository, so its handful of files are fetched individually.
PIDP10_RAW=https://raw.githubusercontent.com/obsolescence/pidp10
PIDP10_REF=580167a89a074c800973d68070a87f865a4784e6

X11=/opt/X11
BUILT=()
SKIPPED=()

say()  { printf '\n\033[1m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '\033[33m    %s\033[0m\n' "$*"; }
skip() { warn "skipping $1: $2"; SKIPPED+=("$1 -- $2"); }

# ---------------------------------------------------------------------------
# preflight
# ---------------------------------------------------------------------------

preflight() {
	local missing=0 tool

	if [ "$(uname -s)" != "Darwin" ]; then
		echo "build.sh is the macOS build; on Linux use install/install-rpdp.sh" >&2
		exit 1
	fi
	for tool in cc make git curl perl pkg-config; do
		if ! command -v "$tool" >/dev/null 2>&1; then
			warn "missing $tool"
			[ "$tool" = cc ] && warn "run 'xcode-select --install'"
			missing=1
		fi
	done
	if ! command -v sdl2-config >/dev/null 2>&1; then
		warn "missing SDL2 -- run 'brew install sdl2'"
		missing=1
	fi
	[ $missing -eq 0 ] || exit 1
}

# fetch <dir> <url> <ref> -- shallow checkout of one commit
fetch() {
	local dir="$SRC/$1" url="$2" ref="$3"

	if [ -d "$dir/.git" ]; then
		info "$1: already fetched"
		return 0
	fi
	mkdir -p "$dir"
	git -C "$dir" init -q || return 1
	git -C "$dir" remote add origin "$url" || return 1
	if [ "${RPDP_PIN:-1}" = "1" ]; then
		info "$1: fetching ${ref:0:8} from $url"
	else
		info "$1: fetching default branch from $url"
		ref=HEAD
	fi
	git -C "$dir" fetch -q --depth 1 origin "$ref" || return 1
	git -C "$dir" checkout -q FETCH_HEAD || return 1
}

# ---------------------------------------------------------------------------
# SDL2 companion libraries
#
# SDL2_net and SDL2_mixer are part of neither macOS nor SDL2 itself.  Use
# Homebrew's if they are installed, otherwise build static copies here, so
# that the port works without write access to /opt/homebrew.
# ---------------------------------------------------------------------------

COMPANION_CFLAGS=""
COMPANION_LIBS=""
AUTOTOOLS_NOOP="ACLOCAL=: AUTOCONF=: AUTOHEADER=: AUTOMAKE=:"

# sdl_companion <pkg-config name> <dir> <url> <ref> [configure args...]
sdl_companion() {
	local pc="$1" dir="$2" url="$3" ref="$4"
	shift 4

	COMPANION_CFLAGS=""
	COMPANION_LIBS=""

	if pkg-config --exists "$pc" 2>/dev/null; then
		info "$pc: using $(pkg-config --modversion "$pc") from Homebrew"
		COMPANION_CFLAGS="$(pkg-config --cflags "$pc")"
		COMPANION_LIBS="$(pkg-config --libs "$pc")"
		return 0
	fi

	if [ -f "$PREFIX/lib/lib$pc.a" ]; then
		info "$pc: using the static copy built earlier"
	else
		info "$pc: no Homebrew package, building a static copy"
		fetch "$dir" "$url" "$ref" || return 1
		# git does not preserve modification times, so configure and
		# Makefile.in can come out of a fresh checkout looking older than
		# the configure.ac and Makefile.am they were generated from.  make
		# then tries to re-run automake, which macOS does not ship.  Touch
		# the generated files, and neutralise the maintainer rules in case
		# the timestamps still tie.
		( cd "$SRC/$dir" && touch aclocal.m4 configure Makefile.in ) 2>/dev/null
		(
			cd "$SRC/$dir" &&
			./configure --prefix="$PREFIX" --disable-shared --enable-static "$@" &&
			make -j"$(sysctl -n hw.ncpu)" $AUTOTOOLS_NOOP &&
			make install $AUTOTOOLS_NOOP
		) > "$WORK/$dir.log" 2>&1 || {
			warn "build failed, see $WORK/$dir.log"
			return 1
		}
	fi
	COMPANION_CFLAGS="-I$PREFIX/include/SDL2"
	COMPANION_LIBS="$PREFIX/lib/lib$pc.a"
}

# ---------------------------------------------------------------------------
# the simulators
# ---------------------------------------------------------------------------

# vt05, vt52 and dp3300 are plain SDL2 and build unmodified.
build_vt05() {
	say "vt52 / vt05 / dp3300 (DEC and Datapoint terminals)"
	fetch vt05 "$VT05_URL" "$VT05_REF" || { skip "vt52/vt05/dp3300" "fetch failed"; return; }
	( cd "$SRC/vt05" && make vt05 vt52 dp3300 ) > "$WORK/vt05.log" 2>&1 || {
		skip "vt52/vt05/dp3300" "build failed, see $WORK/vt05.log"; return
	}
	install -m 755 "$SRC/vt05/vt05" "$SRC/vt05/vt52" "$SRC/vt05/dp3300" "$BINDIR/"
	BUILT+=(vt05 vt52 dp3300)
	info "ok"
}

# tvcon talks to the PiDP-10 over a raw socket, so it needs SDL2_net.
build_tvcon() {
	say "tvcon (Knight TV)"
	sdl_companion SDL2_net SDL_net "$SDLNET_URL" "$SDLNET_REF" || {
		skip tvcon "SDL2_net unavailable"; return
	}
	fetch pdp11 "$PDP11_URL" "$PDP11_REF" || { skip tvcon "fetch failed"; return; }
	(
		cd "$SRC/pdp11/tvcon" &&
		cc -O3 -w $(sdl2-config --cflags) $COMPANION_CFLAGS \
		   -o tvcon tvcon.c $COMPANION_LIBS $(sdl2-config --libs)
	) > "$WORK/tvcon.log" 2>&1 || {
		skip tvcon "build failed, see $WORK/tvcon.log"; return
	}
	install -m 755 "$SRC/pdp11/tvcon/tvcon" "$BINDIR/"
	BUILT+=(tvcon)
	info "ok"
}

# tek4010 is a GTK3 program.  Upstream supports macOS (see its macos.txt),
# but GTK3 is a large dependency, so it is optional here.
build_tek4010() {
	say "tek4010 (Tektronix 4010)"
	if ! pkg-config --exists gtk+-3.0 2>/dev/null; then
		skip tek4010 "GTK3 not installed. Run 'brew install gtk+3' and then './build.sh tek4010'"
		return
	fi
	fetch tek4010 "$TEK_URL" "$TEK_REF" || { skip tek4010 "fetch failed"; return; }
	( cd "$SRC/tek4010" && make ) > "$WORK/tek4010.log" 2>&1 || {
		skip tek4010 "build failed, see $WORK/tek4010.log"; return
	}
	install -m 755 "$SRC/tek4010/tek4010" "$BINDIR/"
	BUILT+=(tek4010)
	info "ok"
}

# The Imlac is the Open SIMH simulator.  Its makefile enables libpng but
# only adds -lz when it also finds zlib.h, and on macOS zlib lives inside
# the SDK rather than in any directory it searches, so the link fails on
# _zlibVersion.
build_imlac() {
	say "imlac (Imlac PDS-1, Open SIMH)"
	fetch simh "$SIMH_URL" "$SIMH_REF" || { skip imlac "fetch failed"; return; }
	if ! grep -q -- '-lpng -lz' "$SRC/simh/makefile"; then
		sed -i '' 's/OS_LDFLAGS += -lpng/OS_LDFLAGS += -lpng -lz/' "$SRC/simh/makefile"
	fi
	( cd "$SRC/simh" && make imlac ) > "$WORK/imlac.log" 2>&1 || {
		skip imlac "build failed, see $WORK/imlac.log"; return
	}
	install -m 755 "$SRC/simh/BIN/imlac" "$BINDIR/"
	BUILT+=(imlac)
	info "ok"
}

# sty is the noisy Teletype: suckless st plus SDL2_mixer for the sound
# samples.  It is the one X11 program in the set, so it needs XQuartz.
build_sty() {
	local f

	say "sty (noisy Teletype console)"
	if [ ! -d "$X11" ]; then
		skip sty "XQuartz not installed, see https://www.xquartz.org"
		return
	fi
	sdl_companion SDL2_mixer SDL_mixer "$SDLMIX_URL" "$SDLMIX_REF" \
		--disable-music-ogg --disable-music-flac --disable-music-mod \
		--disable-music-midi --disable-music-mp3 --disable-music-opus \
		--disable-music-gme --disable-music-wavpack || {
		skip sty "SDL2_mixer unavailable"; return
	}

	mkdir -p "$SRC/sty33"
	for f in Makefile config.h arg.h st.c st.h x.c win.h sounds.c LICENSE; do
		[ -s "$SRC/sty33/$f" ] && continue
		info "sty33: fetching $f"
		curl -fsSL -o "$SRC/sty33/$f" "$PIDP10_RAW/$PIDP10_REF/src/sty33/$f" || {
			skip sty "could not fetch $f"; return
		}
	done
	cp "$HERE/files/sty33-config.mk" "$SRC/sty33/config.mk"
	patch_sounds "$SRC/sty33/sounds.c" || { skip sty "could not patch sounds.c"; return; }

	# rpdp.sh sets $RPDP_SOUNDS, but bake in where the samples will live
	# as well, so that running bin/sty by hand is not silent.
	(
		cd "$SRC/sty33" &&
		make clean >/dev/null 2>&1
		make SOUNDDIR="$BINDIR/sounds" \
		     SDL_MIXER_CFLAGS="$COMPANION_CFLAGS" \
		     SDL_MIXER_LIBS="$COMPANION_LIBS"
	) > "$WORK/sty.log" 2>&1 || {
		skip sty "build failed, see $WORK/sty.log"; return
	}
	install -m 755 "$SRC/sty33/sty" "$BINDIR/"
	BUILT+=(sty)
	info "ok"
}

# sounds.c hardcodes /opt/pidp10/bin/sounds for its 40 wav samples, which
# would mean installing into a root-owned directory.  Turn the paths into
# bare file names and look the directory up at run time instead, so that
# the whole of rpdp can live under $HOME.
patch_sounds() {
	local f="$1"

	grep -q RPDP_SOUNDS "$f" && return 0
	perl -0pi -e 's{\A}{#include <stdio.h>\n#include <stdlib.h>\n#include <string.h>\n}' "$f"
	perl -0pi -e 's{#include "SDL_image\.h"\n}{}g' "$f"
	perl -0pi -e 's{"/opt/pidp10/bin/sounds/}{"}g' "$f"
	perl -0pi -e 's{\Q_sample[i] = Mix_LoadWAV(_waveFileNames[i]);\E}{{
            char _path[1024];
            const char *_dir = getenv("RPDP_SOUNDS");
            if (_dir == NULL || *_dir == 0) _dir = SOUNDDIR;
            snprintf(_path, sizeof _path, "%s/%s", _dir, _waveFileNames[i]);
            _sample[i] = Mix_LoadWAV(_path);
        }}g' "$f"
	grep -q RPDP_SOUNDS "$f"
}

# macOS has not shipped a telnet client since High Sierra, and most of the
# simulators run one inside their pseudo-terminal.
build_rtelnet() {
	say "rtelnet (fallback telnet client)"
	cc -O2 -Wall -o "$BINDIR/rtelnet" "$HERE/src/rtelnet.c" > "$WORK/rtelnet.log" 2>&1 || {
		skip rtelnet "build failed, see $WORK/rtelnet.log"; return
	}
	BUILT+=(rtelnet)
	info "ok"
}

# Install <file>.new over <file>, carrying across the PiDP-10 host name the
# user configured earlier so that a rebuild does not silently reset it.
keep_setting() {
	local target="$1" fresh="$1.new" host=""

	if [ -f "$target" ]; then
		host="$(sed -n 's/^pidpremote="\(.*\)"/\1/p' "$target")"
		[ -n "$host" ] ||
			host="$(sed -n 's/.*connect=\([^:]*\):10003.*/\1/p' "$target")"
	fi
	mv "$fresh" "$target"
	[ -n "$host" ] && [ "$host" != pidp10.local ] || return 0
	sed -i '' "s/^pidpremote=.*/pidpremote=\"$host\"/" "$target"
	sed -i '' "s|connect=[^:]*:10003|connect=$host:10003|" "$target"
}

install_support_files() {
	local user=""

	say "rpdp command and configuration"

	install -m 755 "$HERE/files/rpdp.sh" "$BINDIR/rpdp.sh.new"
	[ -f "$BINDIR/rpdp.sh" ] &&
		user="$(sed -n 's/^piuser="\(.*\)"/\1/p' "$BINDIR/rpdp.sh")"
	keep_setting "$BINDIR/rpdp.sh"
	if [ -n "$user" ] && [ "$user" != pi ]; then
		sed -i '' "s/^piuser=.*/piuser=\"$user\"/" "$BINDIR/rpdp.sh"
	fi

	install -m 644 "$HERE/files/imlac.simh" "$BINDIR/imlac.simh.new"
	keep_setting "$BINDIR/imlac.simh"
	# ssv22.iml is the Imlac's SSV terminal program, and is architecture
	# independent, so reuse the copy already in the repository.
	install -m 644 "$REPO/store-intel/ssv22.iml" "$BINDIR/ssv22.iml"

	info "rpdp.sh, imlac.simh, ssv22.iml"
}

# ---------------------------------------------------------------------------

if [ "${1:-}" = clean ]; then
	rm -rf "$WORK"
	echo "removed $WORK"
	exit 0
fi

preflight
mkdir -p "$SRC" "$PREFIX" "$BINDIR"

targets=("$@")
[ ${#targets[@]} -eq 0 ] && targets=(all)

for t in "${targets[@]}"; do
	case "$t" in
	all)              build_vt05; build_tvcon; build_imlac; build_sty
	                  build_tek4010; build_rtelnet ;;
	vt05|vt52|dp3300) build_vt05 ;;
	tvcon)            build_tvcon ;;
	imlac)            build_imlac ;;
	sty|con)          build_sty ;;
	tek4010|tek)      build_tek4010 ;;
	rtelnet)          build_rtelnet ;;
	*)                echo "unknown target: $t" >&2
	                  echo "try: all vt52 tvcon imlac sty tek4010 rtelnet" >&2
	                  exit 1 ;;
	esac
done
install_support_files

say "summary"
info "built:   ${BUILT[*]+${BUILT[*]}}"
for s in ${SKIPPED[@]+"${SKIPPED[@]}"}; do warn "skipped: $s"; done
info ""
info "binaries are in $BINDIR"
