/* The class, the icon and the keyboard focus of the windows on Linux. */

#include "moonbit.h"

#if defined(_WIN32) || defined(__APPLE__)

MOONBIT_FFI_EXPORT void mission_control_set_program_name(moonbit_bytes_t name) {
  (void)name;
}

MOONBIT_FFI_EXPORT void mission_control_focus_page(void) {}

MOONBIT_FFI_EXPORT void mission_control_watch_focus(void) {}

#else

/* Proton links GTK 3 and X11. A type check needs no headers with these declarations. */
typedef unsigned long XID;
typedef struct _XDisplay Display;
typedef struct _GdkDisplay GdkDisplay;
typedef struct _GdkWindow GdkWindow;
typedef struct _GList {
  void *data;
  struct _GList *next;
  struct _GList *prev;
} GList;

/* The start of an X11 event for a change of the focus. */
typedef struct {
  int type;
  unsigned long serial;
  int send_event;
  Display *display;
  XID window;
  int mode;
  int detail;
} FocusEvent;

/* The start of an X11 event of an extension. */
typedef struct {
  int type;
  unsigned long serial;
  int send_event;
  Display *display;
  int extension;
  int evtype;
  unsigned int cookie;
  void *data;
} ExtensionEvent;

/* The start of the data of XInput 2 for a change of the focus. */
typedef struct {
  int type;
  unsigned long serial;
  int send_event;
  Display *display;
  int extension;
  int evtype;
  unsigned long time;
  int device;
  int source;
  int detail;
  XID root;
  XID window;
} InputFocusEvent;

extern long g_get_monotonic_time(void);
extern void g_set_prgname(const char *name);
extern void g_list_free(GList *list);
extern void gdk_set_program_class(const char *name);
extern GdkDisplay *gdk_display_get_default(void);
extern void gdk_x11_display_error_trap_push(GdkDisplay *display);
extern void gdk_x11_display_error_trap_pop_ignored(GdkDisplay *display);
extern Display *gdk_x11_display_get_xdisplay(GdkDisplay *display);
extern XID gdk_x11_window_get_xid(GdkWindow *window);
extern void gdk_window_add_filter(GdkWindow *window,
                                  int (*filter)(void *, void *, void *),
                                  void *data);
extern void gtk_window_set_default_icon_name(const char *name);
extern GList *gtk_window_list_toplevels(void);
extern int gtk_window_is_active(void *window);
extern GdkWindow *gtk_widget_get_window(void *widget);
extern int XQueryTree(Display *display, XID window, XID *root, XID *parent,
                      XID **children, unsigned int *count);
extern int XSetInputFocus(Display *display, XID window, int revert_to,
                          unsigned long time);
extern int XFree(void *data);
extern int XQueryExtension(Display *display, const char *name, int *opcode,
                           int *first_event, int *first_error);

enum { REVERT_TO_PARENT = 2, CURRENT_TIME = 0 };
enum { FOCUS_IN = 9, EXTENSION_EVENT = 35 };
enum { NOTIFY_ANCESTOR = 0, NOTIFY_INFERIOR = 2, NOTIFY_NONLINEAR = 3 };
enum { FILTER_CONTINUE = 0 };

/* How often the page can take the focus back from its outer window in one second. */
enum { FOCUS_LIMIT = 5, ONE_SECOND = 1000000 };

/* GTK uses the name as the app ID on Wayland, and both as WM_CLASS on X11. Without an icon of
   this name in the theme, the windows have no icon. GTK copies the text, which is UTF-8 with
   a zero at the end. */
MOONBIT_FFI_EXPORT void mission_control_set_program_name(moonbit_bytes_t name) {
  g_set_prgname((const char *)name);
  gdk_set_program_class((const char *)name);
  gtk_window_set_default_icon_name((const char *)name);
}

/* The window of the page is the innermost one. A dialog of GTK has no inner window, and the
   result is then the window itself. */
static XID innermost(Display *display, XID window) {
  for (;;) {
    XID root = 0;
    XID parent = 0;
    XID *children = 0;
    unsigned int count = 0;
    if (!XQueryTree(display, window, &root, &parent, &children, &count)) {
      return window;
    }
    XID top = count > 0 ? children[count - 1] : 0;
    if (children != 0) {
      XFree(children);
    }
    if (top == 0) {
      return window;
    }
    window = top;
  }
}

static void focus_inner(GdkDisplay *gdk_display, XID outer) {
  Display *display = gdk_x11_display_get_xdisplay(gdk_display);
  /* The page can end between these requests. */
  gdk_x11_display_error_trap_push(gdk_display);
  XID page = innermost(display, outer);
  if (page != outer) {
    XSetInputFocus(display, page, REVERT_TO_PARENT, CURRENT_TIME);
  }
  gdk_x11_display_error_trap_pop_ignored(gdk_display);
}

/* Proton allows only the X11 backend of GDK, so each window of GTK has an X11 window. */
MOONBIT_FFI_EXPORT void mission_control_focus_page(void) {
  GdkDisplay *gdk_display = gdk_display_get_default();
  if (gdk_display == 0) {
    return;
  }
  GList *windows = gtk_window_list_toplevels();
  for (GList *item = windows; item != 0; item = item->next) {
    GdkWindow *window = gtk_widget_get_window(item->data);
    if (window == 0 || !gtk_window_is_active(item->data)) {
      continue;
    }
    focus_inner(gdk_display, gdk_x11_window_get_xid(window));
  }
  g_list_free(windows);
}

/* Reads the window and the detail when the event gives the focus to a window. GDK uses XInput 2
   when the X server has it, and then it gets no event of the core protocol for the focus. Both
   have the same numbers for the event and its details. */
static int read_focus_in(const void *x_event, XID *window, int *detail) {
  const FocusEvent *core = x_event;
  if (core->type == FOCUS_IN) {
    *window = core->window;
    *detail = core->detail;
    return 1;
  }
  const ExtensionEvent *event = x_event;
  /* GDK gets the data before it calls the filters. */
  if (event->type != EXTENSION_EVENT || event->evtype != FOCUS_IN || event->data == 0) {
    return 0;
  }
  int opcode = 0;
  int first_event = 0;
  int first_error = 0;
  if (!XQueryExtension(event->display, "XInputExtension", &opcode, &first_event,
                       &first_error) ||
      event->extension != opcode) {
    return 0;
  }
  const InputFocusEvent *input = event->data;
  *window = input->window;
  *detail = input->detail;
  return 1;
}

/* A window manager can give the focus to the outer window again after the page has it, for
   example when it shows the workspace of a new window. GTK sees no change then, because the
   window was active before. A window manager that always takes the focus back must not keep
   the app busy, so there is a limit. */
static int keep_page_focus(void *x_event, void *event, void *data) {
  (void)event;
  (void)data;
  XID window = 0;
  int detail = 0;
  /* With the other details, the focus is on an inner window, or it follows the pointer. */
  if (!read_focus_in(x_event, &window, &detail) ||
      (detail != NOTIFY_ANCESTOR && detail != NOTIFY_INFERIOR &&
       detail != NOTIFY_NONLINEAR)) {
    return FILTER_CONTINUE;
  }
  static long start = 0;
  static int count = 0;
  long now = g_get_monotonic_time();
  if (count == 0 || now - start > ONE_SECOND) {
    start = now;
    count = 0;
  }
  if (count < FOCUS_LIMIT) {
    count++;
    focus_inner(gdk_display_get_default(), window);
  }
  return FILTER_CONTINUE;
}

/* GDK gets the events of the windows of GTK only. The page has its own connection. */
MOONBIT_FFI_EXPORT void mission_control_watch_focus(void) {
  if (gdk_display_get_default() != 0) {
    gdk_window_add_filter(0, keep_page_focus, 0);
  }
}

#endif
