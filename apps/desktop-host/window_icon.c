/* The icon of the window. */

#include "moonbit.h"

#if defined(_WIN32)

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

#pragma comment(lib, "user32.lib")

/* Proton gives the icon of the package this ID in the program. A build without the
   package has no icon. */
#define APP_ICON_ID 1

/* The icon in the size that the system uses for the window. The system owns it. */
static LPARAM app_icon(HWND window, int width, int height) {
  UINT dpi = GetDpiForWindow(window);
  return (LPARAM)LoadImageW(GetModuleHandleW(NULL), MAKEINTRESOURCEW(APP_ICON_ID),
                            IMAGE_ICON, GetSystemMetricsForDpi(width, dpi),
                            GetSystemMetricsForDpi(height, dpi), LR_SHARED);
}

static BOOL CALLBACK set_icon(HWND window, LPARAM process) {
  DWORD owner = 0;
  GetWindowThreadProcessId(window, &owner);
  if (owner == (DWORD)process) {
    LPARAM big = app_icon(window, SM_CXICON, SM_CYICON);
    LPARAM small_one = app_icon(window, SM_CXSMICON, SM_CYSMICON);
    /* A posted message does not wait for a window of a different thread. */
    if (big != 0) {
      PostMessageW(window, WM_SETICON, ICON_BIG, big);
    }
    if (small_one != 0) {
      PostMessageW(window, WM_SETICON, ICON_SMALL, small_one);
    }
  }
  return TRUE;
}

/* Proton puts the icon only in the program, and Windows does not use that one for the
   title bar and the taskbar. */
MOONBIT_FFI_EXPORT void mission_control_set_window_icons(void) {
  EnumWindows(set_icon, (LPARAM)GetCurrentProcessId());
}

#else

MOONBIT_FFI_EXPORT void mission_control_set_window_icons(void) {}

#endif
