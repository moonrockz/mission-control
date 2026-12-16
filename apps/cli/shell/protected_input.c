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
#endif

int mc_read_github_token(unsigned char *out, int capacity) {
#ifdef _WIN32
  HANDLE input = GetStdHandle(STD_INPUT_HANDLE);
  DWORD mode, unused;
  if (!GetConsoleMode(input, &mode) ||
      !GetConsoleMode(GetStdHandle(STD_OUTPUT_HANDLE), &unused) ||
      !GetConsoleMode(GetStdHandle(STD_ERROR_HANDLE), &unused) ||
      !SetConsoleMode(input, mode & ~(ENABLE_ECHO_INPUT | ENABLE_LINE_INPUT | ENABLE_PROCESSED_INPUT)))
    return 0;
#else
  struct termios mode, hidden;
  if (!isatty(0) || !isatty(1) || !isatty(2) || tcgetattr(0, &mode)) return 0;
  hidden = mode;
  hidden.c_lflag &= ~(ECHO | ECHONL | ICANON | ISIG | IEXTEN);
  hidden.c_cc[VMIN] = 1;
  hidden.c_cc[VTIME] = 0;
  if (tcsetattr(0, TCSAFLUSH, &hidden)) return 0;
#endif
  int n = 0, result = 0, invalid = 0;
  fputs("GitHub personal access token (hidden, Enter to submit, Ctrl+C to cancel): ", stderr);
  fflush(stderr);
  for (;;) {
#ifdef _WIN32
    WCHAR ch;
    DWORD count;
    if (!ReadConsoleW(input, &ch, 1, &count, NULL) || count != 1) break;
#else
    unsigned char ch;
    struct pollfd fd = { 0, POLLIN, 0 };
    if (poll(&fd, 1, -1) < 1 || !(fd.revents & POLLIN)) break;
    if (read(0, &ch, 1) != 1) break;
#endif
    if (ch == 3 || ch == 4 || ch == 27) break;
    if (ch == '\r' || ch == '\n') {
      if (!invalid) result = n;
      break;
    }
    if (ch == 8 || ch == 127) {
      if (n) out[--n] = 0;
    } else if (ch < 33 || ch > 126 || n >= capacity) {
      invalid = 1;
    } else {
      out[n++] = (unsigned char)ch;
    }
  }
#ifdef _WIN32
  FlushConsoleInputBuffer(input);
  if (!SetConsoleMode(input, mode)) result = 0;
#else
  int restored;
  do { restored = tcsetattr(0, TCSAFLUSH, &mode); } while (restored && errno == EINTR);
  if (restored) result = 0;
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
