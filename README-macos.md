# RPDP on macOS

Turn a Mac into a Knight TV, DEC VT-52, Datapoint 3300, Tektronix 4010,
Imlac or Teletype terminal for your PiDP-10.

`store-intel` and `store-pi64` contain Linux executables, which a Mac
cannot run, and none of the upstream simulators publish macOS builds. So
on a Mac rpdp builds the terminals from source. The build is scripted, it
needs no root, and it puts everything inside this checkout.

Tested on macOS 26 (Apple Silicon). It should build the same way on an
Intel Mac, though that has not been tried.

---

## 1. Before you start

Install Apple's command line tools and [Homebrew](https://brew.sh), then:

```sh
brew install sdl2
```

That is all you need for the Knight TV, the VT-52, the VT05, the Datapoint
3300 and the Imlac. Two terminals want a little more:

| If you want | Install |
| --- | --- |
| `rpdp con`, the noisy Teletype | [XQuartz](https://www.xquartz.org) — it is the only X11 program here |
| `rpdp tek`, the Tektronix 4010 | `brew install gtk+3` |

Both are optional. The build reports what it is missing and carries on
without it, and you can add either one later and rebuild just that
terminal.

You do **not** need a telnet client. macOS has not shipped one since High
Sierra and most of the simulators run telnet inside their own terminal
window, so rpdp builds a small one (`rtelnet`) and uses it automatically.
If you prefer the real thing, `brew install telnet` and rpdp will pick it
up instead.

## 2. Install

```sh
git clone https://github.com/obsolescence/rpdp
cd rpdp
./install/install-rpdp-macos.sh
```

The installer asks before each step, so answering `n` anywhere is safe. It
will:

1. build the terminal simulators into `rpdp/bin` (a few minutes the first
   time, as it fetches the upstream sources),
2. copy the Teletype sound samples in alongside them,
3. install the TELETYPE 1945-1985 font into `~/Library/Fonts`,
4. symlink `rpdp` into the first writable directory it finds among
   `/usr/local/bin`, `~/.local/bin` and `~/bin`,
5. ask for the hostname and user name of your PiDP-10 and write them into
   `bin/rpdp.sh` and `bin/imlac.simh`.

Nothing is installed outside the checkout except that one symlink and the
font. There is no `sudo` anywhere, and `/opt` and `/usr` are left alone.

If the symlink lands somewhere that is not on your `PATH`, the installer
says so and prints the line to add to `~/.zshrc`.

## 3. Running the terminals

Exactly the same commands as the `pdp` command on the PiDP-10 itself:

| Command | Terminal |
| --- | --- |
| `rpdp tvcon` | Knight TV |
| `rpdp vt52` | DEC VT-52 |
| `rpdp vt05` | DEC VT05 |
| `rpdp dp3300` | Datapoint 3300 |
| `rpdp tek` | Tektronix 4010 storage tube graphics terminal |
| `rpdp imlac` | Imlac PDS-1 terminal/minicomputer |
| `rpdp con` | noisy and slow Teletype console |
| `rpdp telcon` | quiet and fast Teletype console, in a Terminal.app window |
| `rpdp` | ssh to the PiDP-10 and attach to the running simulation |

Each terminal opens its own window and runs in the background, so you can
start several and leave the shell free.

A few things worth knowing:

- **Press F11 for full screen.**
- `rpdp con` starts XQuartz for you if it is not already running. The
  first launch takes a few seconds while XQuartz comes up; after that it
  is immediate.
- `rpdp imlac` — on ITS, type `:tctyp oimlac` after logging in.
- If you want to swap one Teletype for another mid-session, leave the
  first one properly (`Ctrl-]`, then `quit`) or the line stays busy.
- `rpdp` on its own needs ssh access to the Pi, and assumes the PDP-10
  simulation is already running there. `Ctrl-A d` leaves it running.

## 4. Changing which PiDP-10 you talk to

Re-run `./install/install-rpdp-macos.sh` and answer `n` until it asks
about the hostname. Or edit the two lines at the top of `bin/rpdp.sh`:

```sh
pidpremote="pidp10.local"
piuser="pi"
```

and the `connect=` host in `bin/imlac.simh` to match. Remember the
`.local` suffix if the PiDP-10 is on your own network.

## 5. Rebuilding

`build-macos/build.sh` can rebuild everything or just one terminal, and
keeps the hostname you configured:

```sh
./build-macos/build.sh              # everything
./build-macos/build.sh tek4010      # just one, e.g. after brew install gtk+3
./build-macos/build.sh clean        # discard the fetched sources
```

Upstream sources are pinned to the commits this port was tested against.
`RPDP_PIN=0 ./build-macos/build.sh` builds against their current default
branches instead.

## 6. If something goes wrong

**`rpdp: command not found`** — the symlink is not on your `PATH`. Run
`./bin/rpdp.sh tvcon` to check the terminals themselves work, then add the
directory to your `PATH` as the installer described.

**A terminal window opens and immediately disappears** — the simulator
could not reach the PiDP-10. Check the hostname:

```sh
ping pidp10.local
```

and confirm the PDP-10 simulation is actually running on the Pi. To see
the error instead of losing it, run the simulator in the foreground, for
example `./bin/vt52 -B ./bin/rtelnet pidp10.local 10018`.

**`rpdp con` has no sound** — the sound samples were not copied. Re-run
the installer and answer `y` to the sounds question, or set
`RPDP_SOUNDS=/path/to/sounds` before launching.

**`rpdp con` says XQuartz did not start** — open XQuartz once by hand
from `/Applications/Utilities`, then try again. XQuartz publishes
`DISPLAY` through launchd, and rpdp reads it from there.

**A build was skipped** — the build prints why, and the full compiler
output is in `build-macos/work/<name>.log`.

**`brew install` fails with a permissions error** — your Homebrew is owned
by a different user account. Either run `brew` as that user, or take
ownership as Homebrew's own message suggests. Only SDL2 is mandatory;
SDL2_net and SDL2_mixer are built from source when Homebrew does not
provide them, so the build works without them.

---

## How the port works

For anyone maintaining this. The simulators come from six upstream
repositories, all fetched by `build-macos/build.sh` at pinned commits:

| Binary | Upstream | Needs |
| --- | --- | --- |
| `vt52`, `vt05`, `dp3300` | [obsolescence/vt05](https://github.com/obsolescence/vt05) | SDL2 |
| `tvcon` | [aap/pdp11](https://github.com/aap/pdp11), `tvcon/` | SDL2, SDL2_net |
| `imlac` | [open-simh/simh](https://github.com/open-simh/simh), `imlac` target | SDL2 |
| `sty` | [obsolescence/pidp10](https://github.com/obsolescence/pidp10), `src/sty33` | XQuartz, SDL2_mixer |
| `tek4010` | [rricharz/tek4010](https://github.com/rricharz/tek4010) | GTK3 |
| `rtelnet` | `build-macos/src/rtelnet.c`, new here | — |

Most of it compiles unchanged. Four things did not:

- **Open SIMH** enables libpng but only adds `-lz` when it also finds
  `zlib.h`, and on macOS zlib lives inside the SDK rather than in any
  directory its makefile searches. The link then fails on `_zlibVersion`.
  The build adds `-lz` next to `-lpng`.
- **sty's `config.mk`** assumes glibc and a Linux X server: it links
  `-lrt` (part of libSystem here), passes the GNU-ld-only
  `-Wl,--allow-shlib-undefined`, and looks for X11 under `/usr/X11R6`
  instead of XQuartz's `/opt/X11`. `build-macos/files/sty33-config.mk`
  replaces it. It also drops SDL2_image and SDL2_ttf, whose headers
  `sounds.c` includes but never uses — it only ever calls SDL_mixer. Xft,
  fontconfig and freetype come from XQuartz so that the headers match the
  libraries `libXft` itself was built against.
- **sty's `sounds.c`** hardcodes `/opt/pidp10/bin/sounds` for its forty
  wav samples, which would mean installing into a root-owned directory.
  The build rewrites those paths to bare file names and resolves the
  directory at run time from `$RPDP_SOUNDS`, which is how rpdp stays
  entirely inside the checkout.
- **`rpdp.sh`** needed a macOS version: `lxterminal` becomes Terminal.app
  driven by `osascript`, `rpdp con` starts XQuartz and takes `DISPLAY`
  from launchd, telnet falls back to `rtelnet`, and the script resolves
  its own directory (following the `rpdp` symlink) instead of assuming
  `/opt/rpdp`.

`rtelnet` is the one piece of new code: about 200 lines implementing
enough of RFC 854 to talk to a SIMH console. It offers binary mode and
suppress-go-ahead, refuses every other option it is offered, answers
terminal-type subnegotiation with `$TERM`, and tracks what has already
been agreed so a reply cannot start a negotiation loop.

### Why no prebuilt binaries

`store-intel` and `store-pi64` hold committed binaries, but there is no
`store-macos`. Mach-O executables record the full path of every library
they link, for instance
`/opt/homebrew/opt/sdl2-compat/lib/libSDL2-2.0.0.dylib`. That path
depends on which SDL2 formula Homebrew installed and on whether Homebrew
lives in `/opt/homebrew` (Apple Silicon) or `/usr/local` (Intel), so a
committed binary would fail to launch on plenty of otherwise healthy
Macs. Building from source takes a couple of minutes once and always
matches the machine it runs on.
