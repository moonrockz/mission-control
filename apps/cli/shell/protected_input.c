/* Only a native, interactive terminal can supply a token. No echo, command
 * arguments, environment variables, history or ordinary setup line reader. */
#include <stdio.h>
#ifdef _WIN32
#include <windows.h>
#include <io.h>
#else
#include <unistd.h>
#include <errno.h>
#include <termios.h>
#include <poll.h>
#include <signal.h>
#endif

/* The results without a token. */
#define MC_UNAVAILABLE (-1)
#define MC_CANCELLED (-2)
#define MC_UNUSABLE (-3)

/* A signal from outside can end the program while the terminal is hidden. The
 * handler first shows the typing again, and the signal then has its usual
 * effect. `shown` stops an entry that a different handler lets continue. */
#ifdef _WIN32
static HANDLE hidden_input;
static DWORD usual_mode;
static volatile LONG shown;
static BOOL WINAPI show_typing(DWORD event) {
  (void)event;
  shown = 1;
  SetConsoleMode(hidden_input, usual_mode);
  return FALSE;
}
#else
#define MC_SIGNALS 4
static const int signals[MC_SIGNALS] = { SIGHUP, SIGINT, SIGQUIT, SIGTERM };
static struct sigaction usual_action[MC_SIGNALS];
static struct termios usual_mode;
static volatile sig_atomic_t shown;
static void show_typing(int sig) {
  int kept = errno;
  shown = 1;
  tcsetattr(0, TCSANOW, &usual_mode);
  for (int i = 0; i < MC_SIGNALS; i++)
    if (signals[i] == sig) sigaction(sig, &usual_action[i], NULL);
  raise(sig);
  errno = kept;
}
static void watch_signals(void) {
  struct sigaction watch;
  watch.sa_handler = show_typing;
  watch.sa_flags = 0;
  sigfillset(&watch.sa_mask);
  for (int i = 0; i < MC_SIGNALS; i++) {
    sigaction(signals[i], NULL, &usual_action[i]);
    if (usual_action[i].sa_handler != SIG_IGN) sigaction(signals[i], &watch, NULL);
  }
}
static void leave_signals(void) {
  for (int i = 0; i < MC_SIGNALS; i++) sigaction(signals[i], &usual_action[i], NULL);
}
#endif

/* Read one token and give its length, or a negative result. A token has
 * printable ASCII only. A refused character or a long input refuses the whole
 * token, and nothing is cut off. */
int mc_read_github_token(unsigned char *out, int capacity) {
#ifdef _WIN32
  HANDLE input = GetStdHandle(STD_INPUT_HANDLE);
  DWORD mode, unused;
  if (!GetConsoleMode(input, &mode) ||
      !GetConsoleMode(GetStdHandle(STD_OUTPUT_HANDLE), &unused) ||
      !GetConsoleMode(GetStdHandle(STD_ERROR_HANDLE), &unused))
    return MC_UNAVAILABLE;
  hidden_input = input;
  usual_mode = mode;
  shown = 0;
  SetConsoleCtrlHandler(show_typing, TRUE);
  if (!SetConsoleMode(input, mode & ~(ENABLE_ECHO_INPUT | ENABLE_LINE_INPUT | ENABLE_PROCESSED_INPUT))) {
    SetConsoleCtrlHandler(show_typing, FALSE);
    return MC_UNAVAILABLE;
  }
#else
  struct termios mode, hidden;
  if (!isatty(0) || !isatty(1) || !isatty(2) || tcgetattr(0, &mode)) return MC_UNAVAILABLE;
  hidden = mode;
  hidden.c_lflag &= ~(ECHO | ECHONL | ICANON | ISIG | IEXTEN);
  hidden.c_cc[VMIN] = 1;
  hidden.c_cc[VTIME] = 0;
  usual_mode = mode;
  shown = 0;
  watch_signals();
  if (tcsetattr(0, TCSAFLUSH, &hidden)) {
    leave_signals();
    return MC_UNAVAILABLE;
  }
#endif
  int n = 0, result = MC_CANCELLED, refused = 0;
  fputs("GitHub personal access token (hidden, Enter to submit, Ctrl+C to cancel): ", stderr);
  fflush(stderr);
  while (!shown) {
    unsigned int code;
#ifdef _WIN32
    WCHAR ch;
    DWORD count;
    if (!ReadConsoleW(input, &ch, 1, &count, NULL) || count != 1) break;
    code = ch;
#else
    unsigned char ch;
    struct pollfd fd = { 0, POLLIN, 0 };
    if (poll(&fd, 1, -1) < 1 || !(fd.revents & POLLIN)) break;
    if (read(0, &ch, 1) != 1) break;
    code = ch;
#endif
    if (code == 3 || code == 4 || code == 27) break;
    if (code == '\r' || code == '\n') {
      result = refused ? MC_UNUSABLE : n;
      break;
    }
    if (code == 8 || code == 127) {
      if (n) out[--n] = 0;
    } else if (code < 33 || code > 126 || n >= capacity) {
      refused = 1;
    } else {
      out[n++] = (unsigned char)code;
    }
  }
#ifdef _WIN32
  FlushConsoleInputBuffer(input);
  if (!SetConsoleMode(input, mode)) result = MC_UNAVAILABLE;
  SetConsoleCtrlHandler(show_typing, FALSE);
#else
  int restored;
  do { restored = tcsetattr(0, TCSAFLUSH, &mode); } while (restored && errno == EINTR);
  if (restored) result = MC_UNAVAILABLE;
  leave_signals();
#endif
  fputc('\n', stderr);
  return result;
}

/* 0 cancel, 1 poll, 2 copy, 3 copy and open. */
static int device_key(unsigned int key) {
  if (key == 3 || key == 27 || key == 'Q' || key == 'q') return 0;
  if (key == 'C' || key == 'c') return 2;
  if (key == 'O' || key == 'o') return 3;
  return 1;
}

/* Display only on the initiating console. Never write a code to a transcript.
 * Return control to the server for polling at least once every two seconds. */
int mc_github_prompt(const unsigned char *code, int length, int remaining) {
  if (length < 1 || length > 64 || remaining < 1) return 0;
  int wait = remaining < 2000 ? remaining : 2000;
#ifdef _WIN32
  HANDLE input = GetStdHandle(STD_INPUT_HANDLE);
  DWORD mode, other;
  if (!GetConsoleMode(input, &mode) ||
      !GetConsoleMode(GetStdHandle(STD_ERROR_HANDLE), &other) ||
      !SetConsoleMode(input, mode & ~(ENABLE_ECHO_INPUT | ENABLE_LINE_INPUT | ENABLE_PROCESSED_INPUT)))
    return 0;
#else
  struct termios mode, hidden;
  if (!isatty(0) || !isatty(2) || tcgetattr(0, &mode)) return 0;
  hidden = mode;
  hidden.c_lflag &= ~(ECHO | ECHONL | ICANON | ISIG);
  hidden.c_cc[VMIN] = 1;
  hidden.c_cc[VTIME] = 0;
  if (tcsetattr(0, TCSANOW, &hidden)) return 0;
#endif
  fprintf(stderr, "\rGitHub: %.*s  (%ds)", length, code, (remaining + 999) / 1000);
  fflush(stderr);
  int keep = 1;
#ifdef _WIN32
  ULONGLONG end = GetTickCount64() + wait;
  while (keep == 1) {
    ULONGLONG now = GetTickCount64();
    if (now >= end) break;
    DWORD ready = WaitForSingleObject(input, (DWORD)(end - now));
    if (ready == WAIT_TIMEOUT) break;
    INPUT_RECORD record;
    DWORD count;
    if (ready != WAIT_OBJECT_0 || !ReadConsoleInputW(input, &record, 1, &count) || !count) {
      keep = 0;
    } else if (record.EventType == KEY_EVENT && record.Event.KeyEvent.bKeyDown) {
      WCHAR key = record.Event.KeyEvent.uChar.UnicodeChar;
      keep = device_key(key);
    }
  }
  if (!SetConsoleMode(input, mode)) keep = 0;
#else
  struct pollfd fd = { 0, POLLIN, 0 };
  int ready = poll(&fd, 1, wait);
  if (ready != 0) {
    unsigned char key;
    if (ready < 0 || !(fd.revents & POLLIN) || read(0, &key, 1) != 1) keep = 0;
    else keep = device_key(key);
  }
  int restored;
  do { restored = tcsetattr(0, TCSANOW, &mode); } while (restored && errno == EINTR);
  if (restored) keep = 0;
#endif
  fprintf(stderr, "\r%*s\r", length + 18, "");
  fflush(stderr);
  return keep;
}
