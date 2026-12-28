#!/bin/bash
#
#
# install script for rpdp — remote terminal simulators for a PiDP-10
# and an arpanet-zoo server
#

# check this script is NOT run as root
if [ "$(whoami)" == "root" ]; then
    echo script must NOT be run as root
    exit 1
fi

if [ ! -d "/opt/rpdp" ]; then
    echo clone git repo into /opt/
    exit 1
fi

echo 
echo
echo rpdp install script
echo ====================
echo
echo
echo INSTALL TERMINAL SIMULATORS FOR REMOTE CONNECTIONS
echo "  to a PiDP-10, to an arpanet-zoo server, or to both"
echo
echo This script is minimally invasive to your Linux. 
echo All it does outside echo its own directory is, if you allow, 
echo make a link in \/usr\/bin.
echo
echo It does need quite a lot of regular library packages.
echo
echo Re-running the script and answering \'n\' to questions
echo will leave those things unchanged. So it will *not* undo anything
echo that is already installed.
echo 
echo
echo For Linux, but will work under Windows 11 with WSL installed too
echo

read -p "Set required access privileges to rpdp directory? " yn
case $yn in
    [Yy]* )
	    # make sure that the directory does not have root ownership
	    # (in case the user did a simple git clone instead of 
	    #  sudo -u pi git clone...)
	    myusername=$(whoami)
	    mygroup=$(id -g -n)
	    sudo chown -R $myusername:$mygroup /opt/rpdp
        echo "...Done."
	    ;;
    [Nn]* ) ;;
        * ) echo "Please answer yes or no.";;
esac
echo
#
# ---------------------------
# Determine architecture & create bin dir
# ---------------------------
echo
read -p "Create rpdp/bin directory with right binaries for your computer? " yn
case $yn in
    [Yy]* ) 
        echo "...Determining architecture (X86 or Pi)..."
        if [ "$(uname -m)" == "x86_64" ]; then
            archi="intel"
        elif [ "$(uname -m)" == "aarch64" ]; then
            archi="pi64"
        else
            echo "...Did not recognize either X86_64 (PC) or aarch64 (Raspberry Pi)"
            echo "...Stopping install - no suitable binaries"
            echo "...You could compile from source though."
            exit 1
        fi
        echo "...Done."
        echo
        echo "Creating and copying files to \/opt\/rpdp\/bin directory..."
        if [ -d "/opt/rpdp/bin" ]; then
            rm -rf "/opt/rpdp/bin"
        fi
        mkdir /opt/rpdp/bin
        cp /opt/rpdp/store-$archi/* /opt/rpdp/bin
        cp /opt/rpdp/rpdp.sh /opt/rpdp/imlac.simh /opt/rpdp/bin/
        chmod +x /opt/rpdp/bin/rpdp.sh
        echo "...Done."
        ;;
    [Nn]* ) ;;
        * ) echo "Please answer yes or no.";;
esac


# ---------------------------
# Copy control scripts (pdpcontrol, pdp) to /usr/local/bin?
# ---------------------------
echo
read -p "Copy control script link (rpdp) to /usr/local/bin? " yn
case $yn in
    [Yy]* ) 
	    sudo ln -i -s /opt/rpdp/bin/rpdp.sh /usr/local/bin/rpdp
        echo "...Done."
        ;;
    [Nn]* ) ;;
        * ) echo "Please answer yes or no.";;
esac


# ---------------------------
# Install required dependencies
# ---------------------------
echo
read -p "Install required dependencies for running the terminal sims? " yn
case $yn in
    [Yy]* ) 
        # update first...
        sudo apt-get update
        # for simh:
	    sudo apt install -y libpcre3
        sudo apt install -y libsdl2-image-dev
        sudo apt install -y libsdl2-net-dev
	    sudo apt install -y libvdeplug2
	    sudo apt install -y libpcap-dev
        sudo apt install -y lxterminal
	    sudo apt install -y libsdl2-mixer-2.0-0
        sudo apt install -y libsdl2-2.0-0
        sudo apt install -y libxft2
	    #Most systems do not come with telnet installed, so --
        sudo apt-get install -y telnet
        #sudo apt-get install -y telnetd
	# for pdpcontrol: 
	#sudo apt-get -y install expect
        # Install screen
        #sudo apt-get install -y screen
	# Install Tilix, used for pdp view
	#sudo apt -y install tilix
    #sudo apt -y install dconf-editor dconf-cli
    #dconf load /com/gexperts/Tilix/ </opt/pidp10/install/pidp10tilix.conf
        echo "...Done."
        ;;
    [Nn]* ) ;;
        * ) echo "Please answer yes or no.";;
esac


# ---------------------------
# Configure rpdp: the PiDP-10 and/or the arpanet-zoo server
# ---------------------------
echo
read -p "Configure rpdp (host names and user names)? " yn
case $yn in
    [Yy]* )
        # the current answers are the defaults if rpdp.conf exists
        pidp10=""; pidp10_user=""; zoo=""; zoo_user=""; zoodir="arpanet-zoo"
        if [ -r /opt/rpdp/rpdp.conf ]; then . /opt/rpdp/rpdp.conf; fi

        while true; do
            echo
            echo "You can use RPDP with a PiDP-10, with an arpanet-zoo server, or with both."
            echo "Leave a host name blank if you do not have that machine."
            echo ----------------------------------------------------
            read -r -p "Host name of your PiDP-10 [${pidp10}]: " newpidp10
            newpidp10=${newpidp10:-$pidp10}
            if [ -n "$newpidp10" ]; then
                if [[ "$newpidp10" != *"."* ]] && [[ "$newpidp10" != *":"* ]]; then
                    newpidp10="$newpidp10.local"
                fi
                read -r -p "User name on the PiDP-10 [${pidp10_user:-pi}]: " newpiuser
                newpiuser=${newpiuser:-${pidp10_user:-pi}}
            else
                newpiuser=""
            fi
            echo ----------------------------------------------------
            read -r -p "Host name of your arpanet-zoo server [${zoo}]: " newzoo
            newzoo=${newzoo:-$zoo}
            if [ -n "$newzoo" ]; then
                read -r -p "User name on the arpanet-zoo server [${zoo_user}]: " newzoo_user
                newzoo_user=${newzoo_user:-$zoo_user}
                read -r -p "arpanet-zoo directory on that server [$zoodir]: " newzoodir
                newzoodir=${newzoodir:-$zoodir}
            else
                newzoo_user=""; newzoodir=$zoodir
            fi
            echo ----------------------------------------------------
            echo "  PiDP-10:      ${newpidp10:-(none)}   user: ${newpiuser:-(none)}"
            echo "  arpanet-zoo:  ${newzoo:-(none)}   user: ${newzoo_user:-(none)}   dir: ${newzoodir}"
            echo
            read -r -p "Correct? (y/n) " ynnm
            case $ynnm in
                [Yy]*) break ;;
            esac
        done

        cat > /opt/rpdp/rpdp.conf <<EOF
# rpdp configuration - written by install/install-rpdp.sh
# Leave a machine empty if you do not have it.

# your PiDP-10
pidp10="$newpidp10"
pidp10_user="$newpiuser"

# your arpanet-zoo server
zoo="$newzoo"
zoo_user="$newzoo_user"
zoodir="$newzoodir"
EOF
        echo "...Wrote /opt/rpdp/rpdp.conf"
        echo "...Done."

        if [ -n "$newzoo" ]; then
            echo
            read -p "Fetch the arpanet-zoo host list now? (ssh to $newzoo_user@$newzoo) " yn
            case $yn in
                [Yy]* ) /opt/rpdp/bin/rpdp.sh refresh ;;
            esac
        fi
        ;;
    [Nn]* ) ;;
    * ) echo "Please answer yes or no." ;;
esac

echo
echo "Done. Type 'rpdp' for the menu."
echo
