![image](https://user-images.githubusercontent.com/7725197/209851202-7e9bab6d-1ec1-4161-99de-54106cb87166.png)

# RPDP: Remote terminal simulators for the PiDP-10 and the arpanet-zoo

Terminal simulators for remote access to a PiDP-10 — or to the hosts of an
[arpanet-zoo](https://github.com/aap/arpanet-zoo) server, or to both.
Convert a laptop, desktop or second Raspberry Pi into a Knight TV, DEC VT-52,
Teletype 33, Imlac, Tektronix 4010 or Datapoint 3300 terminal.
<br>
Supports:
- Linux X86_64 (Ubuntu)
- Windows 11 with WSL subsystem (Ubuntu)
- Raspberry Pi (Bookworm 64 bit)
<br>
Included terminal simulators:
- Knight TV
- DEC VT-52
- Datapoint 3300
- Tektronix 4010
- Imlac
- Teletype Model 33 (tty33)
<br><br>

![image](https://github.com/obsolescence/rpdp/assets/7725197/db915e52-a471-4657-ab89-e9865446fb9c)

<br>
# Installation:

`cd /opt`  
`sudo git clone -b zoo https://github.com/obsolescence/rpdp`  
`/opt/rpdp/install/install-rpdp.sh`  
<br>
- the install script asks for the host name and user name of your PiDP-10 and of your arpanet-zoo server. Answer only for the machine(s) you have: RPDP works with a PiDP-10 alone, with an arpanet-zoo server alone, or with both.
- the answers are kept in `/opt/rpdp/rpdp.conf`; edit that file (or re-run the installer) to change them.
- for the arpanet-zoo server, passwordless ssh must work and the arpanet-zoo checkout is assumed to be `~/arpanet-zoo` on it (`zoodir` in `rpdp.conf`).


# Use:

`rpdp` shows a small menu: first the terminal you want, then the host or terminal
line it should connect to. The command line can name both and skip the menus:

    rpdp vt52              a VT-52: then a menu of hosts
    rpdp vt52 mit-dms      straight to MIT-DMS on the arpanet-zoo server
    rpdp vt52 p10          straight to its line on the PiDP-10 (10018)
    rpdp vt52 p10:1025     ... to a chosen login line (port) of the PiDP-10
    rpdp refresh           refresh the list of arpanet-zoo hosts

## Terminals:
- `rpdp vt52` -- DEC VT-52 terminal
- `rpdp tvcon` -- Knight TV terminal
- `rpdp dp3300` -- Datapoint 3300 terminal
- `rpdp imlac` -- Imlac terminal/minicomputer
- `rpdp tek` -- Tektronix 4010 storage tube graphics terminal
<br>
Don't forget to press F11 for full-screen mode!

## Teletypes:
- `rpdp con` -- Noisy & Slow Teletype console (default 10 cps, with sound)
- `rpdp telcon` -- Quiet & Fast Teletype console (Fast mode, muted)
<br>
Both Teletype options now use **tty33**, a new Teletype Model 33 simulator (replacing the old `sty` binary): authentic 72-column paper with the TTY33 font, print head, overstrike, margin/end-of-line bells, built-in sounds, scrollback, copy/paste and a settings dialog. Source and details: https://github.com/obsolescence/tty33-teletype-sim
<br>
Don't forget, if you want to switch Teletypes in mid-flight, leave the first Teletype properly (Ctrl-], quit) or the line will not be free for the new one.

<br>

# What you connect to:

## The PiDP-10

The menu lists the PiDP-10's login lines, with what each is normally used for:

| line (port) | normally |
|---|---|
| 1025 | system console, Teletype |
| 10018 | serial terminal, VT-52 |
| 10017 | serial terminal, Tektronix 4010 |
| 10003 | serial terminal, Imlac |
| 10020 | serial terminal, Datapoint 3300 |
| 11100 | Knight TV (tv11) -- `tvcon` only |

A login line is not a terminal type: any terminal can be used on any of the
serial lines (a VT-52 on the system console 1025, a Teletype on 10018, an Imlac
on 10018...). Only the Knight TV needs its own: `tvcon` talks to tv11, not to a
serial line. Other lines (ports) in the PiDP-10's boot.pi can be reached as
`rpdp vt52 p10:10015` and so on.

## The arpanet-zoo server

The menu lists the zoo hosts whose terminal line answers (the host's tty port,
`12000 + 100 * host interface + IMP`, from `arpa list --json`). `rpdp refresh`
fetches that list over ssh and checks the ports; it is cached in
`/opt/rpdp/zoo.list`. Hosts without a terminal line, or whose line is switched
off, are not listed. The list is not refreshed automatically: run `rpdp
refresh` (or choose `r` in the menu) after starting or changing hosts on the zoo.

## The operator consoles (ssh, not a simulator)

The menu also offers:
- `PiDP-10 operator console` -- `ssh -t user@pidp10 pdp`
- `arpanet-zoo host console` -- `arpa console NODE` on the zoo server

or from the command line: `rpdp console` (the PiDP-10) and `rpdp console mit-dms`
(a zoo host).

Both attach to a console session on the remote machine without disturbing it:
the PiDP-10's console is a `screen` session (leave with Ctrl-A, then d), a zoo
host's console is a tmux session (leave with Ctrl-b, then d).

<br>

# Note on operating systems and port numbers:

RPDP is meant for use with a PiDP-10 running ITS. The port numbers above are the
ITS assignments. If your PiDP-10 (or simh machine) runs a different operating
system such as TOPS-10 or TOPS-20, change these port numbers in `rpdp.sh`
(`term_p10port`) to match your system.

<br>
  
# Warning...

Note: very early beta version, and this version particularly *depends on your system using the apt package manager* (Ubuntu, Debian). 
<br>Edit install-rpdp.sh to use any other package manager.
<br>
So far, only tested on Ubuntu 22.04. Let me know of any problems on other systems.
There's been confirmation that the incuded binaries work on Windows 11 with WSL subsystem (Ubuntu). The rpdp script has not been tested on Windows yet though. Feedback requested!
<br>
The install script assumes /usr/local/bin is an existing directory, in your PATH. Otherwise, the command 'rpdp' will not be found; in that case try '/opt/rpdp/bin/rpdp.sh help' to see if that works.

<br>

# Credits:

The Teletype simulator (tty33) includes the TTY33MAlc-Book font, licensed under the SIL Open Font License 1.1 (see OFL.txt), and sound recordings by Hugh Pyle, licensed under Creative Commons Attribution-ShareAlike 4.0.
