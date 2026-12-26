![image](https://user-images.githubusercontent.com/7725197/209851202-7e9bab6d-1ec1-4161-99de-54106cb87166.png)

# RPDP: Remote terminal simulators for the PiDP-10

Terminal simulators for remote access to a PiDP-10.  
Convert a laptop, desktop or second Raspberry Pi into a Knight TV or DEC VT-52 terminal for your PiDP-10.  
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

  
# Installation:

`cd /opt`  
`sudo git clone https://github.com/obsolescence/rpdp`  
`/opt/rpdp/install/install-rpdp.sh`  
`
<br>
- the install script will ask you for the hostname of your PiDP-10 (pidp10, for example) and the user name on the Pi (pi, for example).
- it will modify pdp.sh and imlac.simh, and as this is an early alpha version - in case of trouble, just check those two files


# Use:

Just like the `pdp` command on the PiDP-10 itself, so just type `rpdp vt52` for a VT-52 terminal connection, etc.

## Terminals:
- `rpdp tvcon` -- Knight TV terminal
- `rpdp vt52` -- DEC VT-52 terminal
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

# Note on operating systems and port numbers:

RPDP is meant for use with a PiDP-10 running ITS. The port numbers it uses (1025 for the Teletype console, 10018 for VT52, 10017 for the Tektronix 4010, 10020 for the Datapoint 3300, 10003 for the Imlac) are the ITS assignments. If your PiDP-10 (or simh machine) runs a different operating system such as TOPS-10 or TOPS-20, you need to change these port numbers in rpdp.sh to match your system.

<br>
  
# Warning...

Note: very early beta version, and this version particularly *depends on your system using the apt package manager* (Ubuntu, Debian). 
<br>Edit install-rpdp.sh to use any other package manager.
<br>
So far, only tested on Ubuntu 22.04. Let me know of any problems on other systems.
There's been confirmation that the incuded binaries work on Windows 11 with WSL subsystem (Ubuntu). The bin/pdp.sh has not been tested on Windows yet though. Feedback requested!
<br>
The install script assumes /usr/local/bin is an existing directory, in your PATH. Otherwise, the command 'pdp' will not be found; in that case try '/opt/rpdp/bin/rpdp.sh ?' to see if that works.

<br>

# Credits:

The Teletype simulator (tty33) includes the TTY33MAlc-Book font, licensed under the SIL Open Font License 1.1 (see OFL.txt), and sound recordings by Hugh Pyle, licensed under Creative Commons Attribution-ShareAlike 4.0.
