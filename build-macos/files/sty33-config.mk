# st/sty build settings for macOS.
#
# Replaces the sty33 config.mk from the PiDP-10 repository, which assumes
# glibc and a Linux X server: it links -lrt (librt is part of libSystem on
# macOS), passes -Wl,--allow-shlib-undefined (GNU ld only), and looks for
# X11 under /usr/X11R6 rather than XQuartz's /opt/X11.  SDL2_image and
# SDL2_ttf are dropped as well -- sounds.c includes their headers but only
# ever calls SDL_mixer.
#
# SDL_MIXER_CFLAGS / SDL_MIXER_LIBS are supplied by build.sh, which either
# points them at Homebrew's SDL2_mixer or at a static copy it built itself.

VERSION = 0.9

PKG_CONFIG = pkg-config
X11INC = /opt/X11/include
X11LIB = /opt/X11/lib

# Where the Teletype sound samples live.  sounds.c takes $RPDP_SOUNDS over
# this when it is set, which is how rpdp.sh finds them under $HOME.
SOUNDDIR = /opt/pidp10/bin/sounds

SDL_MIXER_CFLAGS =
SDL_MIXER_LIBS =

# Take fontconfig, freetype and Xft from XQuartz rather than Homebrew, so
# that the headers match the libraries libXft itself was linked against.
X11PC = PKG_CONFIG_PATH=$(X11LIB)/pkgconfig

INCS = -I$(X11INC) \
       `$(X11PC) $(PKG_CONFIG) --cflags fontconfig freetype2 xft` \
       `sdl2-config --cflags` $(SDL_MIXER_CFLAGS)

LIBS = -L$(X11LIB) -lm -lX11 -lutil -lXft \
       $(SDL_MIXER_LIBS) `sdl2-config --libs` \
       `$(X11PC) $(PKG_CONFIG) --libs fontconfig freetype2`

STCPPFLAGS = -DVERSION=\"$(VERSION)\" -DSOUNDDIR=\"$(SOUNDDIR)\" \
             -D_XOPEN_SOURCE=600 -D_DARWIN_C_SOURCE
STCFLAGS = $(INCS) $(STCPPFLAGS) $(CPPFLAGS) $(CFLAGS)
STLDFLAGS = $(LIBS) $(LDFLAGS)
