/*
 * rtelnet - minimal telnet client for the rpdp terminal simulators.
 *
 * macOS has not shipped /usr/bin/telnet since High Sierra, and most of the
 * simulators here expect to run a telnet client inside their pseudo-terminal
 * (vt52 -B telnet host port, and friends).  This is just enough of RFC 854
 * to talk to a SIMH console: it refuses every option it is offered except
 * the handful needed for an 8-bit clean, character-at-a-time connection,
 * and passes everything else straight through.
 *
 * rpdp.sh prefers a real telnet when one is on PATH (brew install telnet)
 * and only falls back to this.
 *
 * usage: rtelnet host port
 */

#include <errno.h>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/select.h>
#include <sys/socket.h>
#include <termios.h>
#include <unistd.h>

#define IAC  255
#define DONT 254
#define DO   253
#define WONT 252
#define WILL 251
#define SB   250
#define SE   240

#define OPT_BINARY 0
#define OPT_ECHO   1
#define OPT_SGA    3
#define OPT_TTYPE  24

#define ESCAPE 035	/* ^] , same as the real telnet */

static int sock = -1;
static struct termios saved_tio;
static int tio_saved = 0;
static int raw_mode = 0;	/* binary in both directions */

/* Remember what we have already agreed to, so that a reply to our reply
 * cannot start an endless negotiation ping-pong. */
static char him[256];		/* peer is doing option */
static char us[256];		/* we are doing option */

static void
restore_tty(void)
{
	if (tio_saved)
		tcsetattr(STDIN_FILENO, TCSADRAIN, &saved_tio);
}

static void
die(const char *msg)
{
	restore_tty();
	fprintf(stderr, "rtelnet: %s: %s\r\n", msg, strerror(errno));
	exit(1);
}

static void
raw_tty(void)
{
	struct termios tio;

	if (!isatty(STDIN_FILENO))
		return;
	if (tcgetattr(STDIN_FILENO, &saved_tio) < 0)
		return;
	tio_saved = 1;
	atexit(restore_tty);
	tio = saved_tio;
	cfmakeraw(&tio);
	tio.c_cc[VMIN] = 1;
	tio.c_cc[VTIME] = 0;
	tcsetattr(STDIN_FILENO, TCSADRAIN, &tio);
}

static void
sendall(const unsigned char *buf, size_t n)
{
	while (n > 0) {
		ssize_t w = write(sock, buf, n);
		if (w < 0) {
			if (errno == EINTR)
				continue;
			die("write");
		}
		buf += w;
		n -= w;
	}
}

static void
respond(unsigned char verb, unsigned char opt)
{
	unsigned char msg[3] = { IAC, verb, opt };
	sendall(msg, 3);
}

/* We are willing to do these ourselves, and happy for the peer to do them. */
static int
wanted(unsigned char opt)
{
	return opt == OPT_BINARY || opt == OPT_SGA || opt == OPT_ECHO;
}

static void
peer_will(unsigned char opt)
{
	int ok = wanted(opt);

	if (him[opt] == ok)
		return;			/* already settled, stay quiet */
	him[opt] = ok;
	respond(ok ? DO : DONT, opt);
	if (opt == OPT_BINARY)
		raw_mode = ok && us[OPT_BINARY];
}

static void
peer_wont(unsigned char opt)
{
	if (!him[opt])
		return;
	him[opt] = 0;
	respond(DONT, opt);
	if (opt == OPT_BINARY)
		raw_mode = 0;
}

static void
peer_do(unsigned char opt)
{
	/* ECHO is the server's job, never ours. */
	int ok = (opt == OPT_BINARY || opt == OPT_SGA || opt == OPT_TTYPE);

	if (us[opt] == ok)
		return;
	us[opt] = ok;
	respond(ok ? WILL : WONT, opt);
	if (opt == OPT_BINARY)
		raw_mode = ok && him[OPT_BINARY];
}

static void
peer_dont(unsigned char opt)
{
	if (!us[opt])
		return;
	us[opt] = 0;
	respond(WONT, opt);
	if (opt == OPT_BINARY)
		raw_mode = 0;
}

/* Answer IAC SB TERMINAL-TYPE SEND IAC SE with our $TERM. */
static void
send_ttype(void)
{
	unsigned char msg[64];
	const char *term = getenv("TERM");
	size_t n;

	if (term == NULL || *term == 0)
		term = "vt100";
	n = strlen(term);
	if (n > sizeof msg - 7)
		n = sizeof msg - 7;
	msg[0] = IAC;
	msg[1] = SB;
	msg[2] = OPT_TTYPE;
	msg[3] = 0;			/* IS */
	memcpy(msg + 4, term, n);
	msg[4 + n] = IAC;
	msg[5 + n] = SE;
	sendall(msg, n + 6);
}

/*
 * Strip telnet commands out of what the peer sent and write the rest to
 * stdout.  State survives between reads because a command can straddle a
 * packet boundary.
 */
static void
from_peer(const unsigned char *buf, size_t n)
{
	static enum { DATA, GOT_IAC, GOT_VERB, GOT_SB, GOT_SB_IAC, GOT_CR } st = DATA;
	static unsigned char verb, subopt;
	unsigned char out[4096];
	size_t o = 0;
	size_t i;

	for (i = 0; i < n; i++) {
		unsigned char c = buf[i];

		switch (st) {
		case DATA:
			if (c == IAC)
				st = GOT_IAC;
			else if (c == '\r' && !raw_mode)
				st = GOT_CR;
			else
				out[o++] = c;
			break;
		case GOT_CR:
			/* CR NUL means a bare carriage return on the wire. */
			out[o++] = '\r';
			if (c != 0) {
				if (c == IAC) {
					st = GOT_IAC;
					break;
				}
				out[o++] = c;
			}
			st = DATA;
			break;
		case GOT_IAC:
			if (c == IAC) {		/* escaped 0xff */
				out[o++] = IAC;
				st = DATA;
			} else if (c == SB) {
				st = GOT_SB;
				subopt = 0;
			} else if (c == DO || c == DONT || c == WILL || c == WONT) {
				verb = c;
				st = GOT_VERB;
			} else {
				st = DATA;	/* NOP, DM, GA ... nothing to do */
			}
			break;
		case GOT_VERB:
			switch (verb) {
			case WILL: peer_will(c); break;
			case WONT: peer_wont(c); break;
			case DO:   peer_do(c);   break;
			case DONT: peer_dont(c); break;
			}
			st = DATA;
			break;
		case GOT_SB:
			if (c == IAC)
				st = GOT_SB_IAC;
			else if (subopt == 0)
				subopt = c;
			break;
		case GOT_SB_IAC:
			if (c == SE) {
				if (subopt == OPT_TTYPE && us[OPT_TTYPE])
					send_ttype();
				st = DATA;
			} else {
				st = GOT_SB;	/* escaped byte inside SB */
			}
			break;
		}

		if (o > sizeof out - 4) {
			write(STDOUT_FILENO, out, o);
			o = 0;
		}
	}
	if (o > 0)
		write(STDOUT_FILENO, out, o);
}

/*
 * Ask what to do at the ^] prompt.  Anything but "quit"/"close" resumes.
 * Returns 1 when the session should end.
 */
static int
command_prompt(void)
{
	char line[64];
	ssize_t n;

	restore_tty();
	fprintf(stderr, "\r\nrtelnet> ");
	fflush(stderr);
	n = read(STDIN_FILENO, line, sizeof line - 1);
	if (n <= 0)
		return 1;
	line[n] = 0;
	raw_tty();
	if (strncmp(line, "q", 1) == 0 || strncmp(line, "close", 5) == 0)
		return 1;
	fprintf(stderr, "\r\n");
	return 0;
}

/* Copy keystrokes to the peer, escaping IAC and (in NVT mode) CR. */
static void
to_peer(const unsigned char *buf, size_t n)
{
	unsigned char out[4096];
	size_t o = 0;
	size_t i;

	for (i = 0; i < n; i++) {
		unsigned char c = buf[i];

		if (c == IAC) {
			out[o++] = IAC;
			out[o++] = IAC;
		} else if (c == '\r' && !raw_mode) {
			out[o++] = '\r';
			out[o++] = 0;	/* RFC 854: CR must be followed by NUL or LF */
		} else {
			out[o++] = c;
		}
		if (o > sizeof out - 4) {
			sendall(out, o);
			o = 0;
		}
	}
	if (o > 0)
		sendall(out, o);
}

static int
connect_to(const char *host, const char *port)
{
	struct addrinfo hints, *res, *ai;
	int fd = -1, err;

	memset(&hints, 0, sizeof hints);
	hints.ai_family = AF_UNSPEC;
	hints.ai_socktype = SOCK_STREAM;
	if ((err = getaddrinfo(host, port, &hints, &res)) != 0) {
		fprintf(stderr, "rtelnet: %s: %s\n", host, gai_strerror(err));
		exit(1);
	}
	for (ai = res; ai != NULL; ai = ai->ai_next) {
		fd = socket(ai->ai_family, ai->ai_socktype, ai->ai_protocol);
		if (fd < 0)
			continue;
		if (connect(fd, ai->ai_addr, ai->ai_addrlen) == 0)
			break;
		close(fd);
		fd = -1;
	}
	freeaddrinfo(res);
	if (fd < 0) {
		fprintf(stderr, "rtelnet: cannot connect to %s %s: %s\n",
			host, port, strerror(errno));
		exit(1);
	}
	return fd;
}

int
main(int argc, char **argv)
{
	unsigned char buf[4096];
	int one = 1;
	int stdin_open = 1;

	if (argc != 3) {
		fprintf(stderr, "usage: rtelnet host port\n");
		return 2;
	}

	signal(SIGPIPE, SIG_IGN);
	sock = connect_to(argv[1], argv[2]);
	setsockopt(sock, IPPROTO_TCP, TCP_NODELAY, &one, sizeof one);

	fprintf(stderr, "Connected to %s.\r\nEscape character is '^]'.\r\n", argv[1]);
	raw_tty();

	/* Offer a character-at-a-time, 8-bit clean session up front. */
	us[OPT_BINARY] = 1;  respond(WILL, OPT_BINARY);
	us[OPT_SGA] = 1;     respond(WILL, OPT_SGA);
	him[OPT_BINARY] = 1; respond(DO, OPT_BINARY);
	him[OPT_SGA] = 1;    respond(DO, OPT_SGA);

	for (;;) {
		fd_set rfds;
		int nfds = (sock > STDIN_FILENO ? sock : STDIN_FILENO) + 1;
		ssize_t n;

		FD_ZERO(&rfds);
		if (stdin_open)
			FD_SET(STDIN_FILENO, &rfds);
		FD_SET(sock, &rfds);
		if (select(nfds, &rfds, NULL, NULL, NULL) < 0) {
			if (errno == EINTR)
				continue;
			die("select");
		}

		if (FD_ISSET(sock, &rfds)) {
			n = read(sock, buf, sizeof buf);
			if (n == 0) {
				fprintf(stderr, "\r\nConnection closed by foreign host.\r\n");
				break;
			}
			if (n < 0) {
				if (errno == EINTR)
					continue;
				die("read");
			}
			from_peer(buf, n);
		}

		if (stdin_open && FD_ISSET(STDIN_FILENO, &rfds)) {
			n = read(STDIN_FILENO, buf, sizeof buf);
			if (n <= 0) {
				/* A closed pipe is not a reason to hang up on the
				 * host; keep draining the connection. */
				stdin_open = 0;
				continue;
			}
			if (n == 1 && buf[0] == ESCAPE) {
				if (command_prompt())
					break;
				continue;
			}
			to_peer(buf, n);
		}
	}

	restore_tty();
	close(sock);
	return 0;
}
