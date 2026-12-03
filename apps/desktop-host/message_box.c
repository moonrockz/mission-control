/* A message box of the system for a failure that happens before a window is open. */

#include "moonbit.h"

#if defined(_WIN32)

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#include <stdlib.h>

#pragma comment(lib, "user32.lib")

/* The UTF-16 text with a zero at the end, or NULL without memory. */
static wchar_t *wide_text(moonbit_bytes_t text) {
  int length = (int)Moonbit_array_length(text);
  int wide = length == 0 ? 0
                         : MultiByteToWideChar(CP_UTF8, 0, (const char *)text,
                                               length, NULL, 0);
  wchar_t *result = (wchar_t *)calloc((size_t)wide + 1, sizeof(wchar_t));
  if (result != NULL && wide > 0) {
    MultiByteToWideChar(CP_UTF8, 0, (const char *)text, length, result, wide);
  }
  return result;
}

/* Both texts are UTF-8. */
MOONBIT_FFI_EXPORT void mission_control_show_failure(moonbit_bytes_t title,
                                                     moonbit_bytes_t text) {
  wchar_t *wide_title = wide_text(title);
  wchar_t *message = wide_text(text);
  MessageBoxW(NULL, message, wide_title, MB_OK | MB_ICONERROR | MB_SETFOREGROUND);
  free(wide_title);
  free(message);
}

#elif defined(__APPLE__)

#include <CoreFoundation/CoreFoundation.h>

/* Both texts are UTF-8. This call needs no application object. */
MOONBIT_FFI_EXPORT void mission_control_show_failure(moonbit_bytes_t title,
                                                     moonbit_bytes_t text) {
  CFStringRef header =
      CFStringCreateWithBytes(NULL, title, Moonbit_array_length(title),
                              kCFStringEncodingUTF8, false);
  CFStringRef message =
      CFStringCreateWithBytes(NULL, text, Moonbit_array_length(text),
                              kCFStringEncodingUTF8, false);
  CFOptionFlags answer = 0;
  if (header != NULL && message != NULL) {
    CFUserNotificationDisplayAlert(0, kCFUserNotificationStopAlertLevel, NULL,
                                   NULL, NULL, header, message, NULL, NULL,
                                   NULL, &answer);
  }
  if (header != NULL) {
    CFRelease(header);
  }
  if (message != NULL) {
    CFRelease(message);
  }
}

#else

/* Proton links GTK 3. A type check needs no GTK headers with these declarations. */
typedef struct _GtkWidget GtkWidget;
extern int gtk_init_check(int *argc, char ***argv);
extern GtkWidget *gtk_message_dialog_new(void *parent, int flags, int type,
                                         int buttons, const char *format, ...);
extern void gtk_window_set_title(void *window, const char *title);
extern int gtk_dialog_run(void *dialog);
extern void gtk_widget_destroy(GtkWidget *widget);

enum { MESSAGE_ERROR = 3, BUTTONS_CLOSE = 2 };

/* Both texts are UTF-8. The MoonBit runtime puts a zero after the bytes of each `Bytes`, so
   GTK can read them as C strings. Without a display there is no box. */
MOONBIT_FFI_EXPORT void mission_control_show_failure(moonbit_bytes_t title,
                                                     moonbit_bytes_t text) {
  if (!gtk_init_check(NULL, NULL)) {
    return;
  }
  GtkWidget *dialog = gtk_message_dialog_new(NULL, 0, MESSAGE_ERROR,
                                             BUTTONS_CLOSE, "%s",
                                             (const char *)text);
  gtk_window_set_title(dialog, (const char *)title);
  gtk_dialog_run(dialog);
  gtk_widget_destroy(dialog);
}

#endif
