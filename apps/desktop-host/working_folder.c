/* The working directory of the window. */

#include "moonbit.h"

#if defined(_WIN32)

#define WIN32_LEAN_AND_MEAN
#include <windows.h>

/* Nobody can delete a folder that is the working directory of a program on Windows. So
   the window uses the home folder of the user. Without one, nothing changes. */
MOONBIT_FFI_EXPORT void mission_control_go_home(void) {
  wchar_t home[MAX_PATH];
  DWORD length = GetEnvironmentVariableW(L"USERPROFILE", home, MAX_PATH);
  if (length > 0 && length < MAX_PATH) {
    SetCurrentDirectoryW(home);
  }
}

#else

#include <stdlib.h>
#include <unistd.h>

/* A program in a folder of a disk prevents the removal of that disk. */
MOONBIT_FFI_EXPORT void mission_control_go_home(void) {
  const char *home = getenv("HOME");
  if (home != NULL && chdir(home) != 0) {
    /* Nothing changes. */
  }
}

#endif
