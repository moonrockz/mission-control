/* The class, the icon and the keyboard focus of the windows on Linux. */

#include "moonbit.h"

#if defined(_WIN32) || defined(__APPLE__)

MOONBIT_FFI_EXPORT void mission_control_set_program_name(moonbit_bytes_t name) {
  (void)name;
}

MOONBIT_FFI_EXPORT void mission_control_focus_page(void) {}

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

extern void g_set_prgname(const char *name);
extern void g_list_free(GList *list);
extern void gdk_set_program_class(const char *name);
extern GdkDisplay *gdk_display_get_default(void);
extern void gdk_x11_display_error_trap_push(GdkDisplay *display);
extern void gdk_x11_display_error_trap_pop_ignored(GdkDisplay *display);
extern Display *gdk_x11_display_get_xdisplay(GdkDisplay *display);
extern XID gdk_x11_window_get_xid(GdkWindow *window);
extern void gtk_window_set_default_icon_name(const char *name);
extern GList *gtk_window_list_toplevels(void);
extern int gtk_window_is_active(void *window);
extern GdkWindow *gtk_widget_get_window(void *widget);
extern int XQueryTree(Display *display, XID window, XID *root, XID *parent,
                      XID **children, unsigned int *count);
extern int XSetInputFocus(Display *display, XID window, int revert_to,
                          unsigned long time);
extern int XFree(void *data);

enum { REVERT_TO_PARENT = 2, CURRENT_TIME = 0 };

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

/* Proton allows only the X11 backend of GDK, so each window of GTK has an X11 window. */
MOONBIT_FFI_EXPORT void mission_control_focus_page(void) {
  GdkDisplay *gdk_display = gdk_display_get_default();
  if (gdk_display == 0) {
    return;
  }
  Display *display = gdk_x11_display_get_xdisplay(gdk_display);
  GList *windows = gtk_window_list_toplevels();
  for (GList *item = windows; item != 0; item = item->next) {
    GdkWindow *window = gtk_widget_get_window(item->data);
    if (window == 0 || !gtk_window_is_active(item->data)) {
      continue;
    }
    XID outer = gdk_x11_window_get_xid(window);
    /* The page can end between these requests. */
    gdk_x11_display_error_trap_push(gdk_display);
    XID page = innermost(display, outer);
    if (page != outer) {
      XSetInputFocus(display, page, REVERT_TO_PARENT, CURRENT_TIME);
    }
    gdk_x11_display_error_trap_pop_ignored(gdk_display);
  }
  g_list_free(windows);
}

#endif
