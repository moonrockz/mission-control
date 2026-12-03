#include "moonbit.h"

/* A program of the subsystem WINDOWS gets no console window. The C runtime then calls
   WinMain, so the entry point must be the one that calls main. */
#if defined(_WIN32)
#pragma comment(linker, "/SUBSYSTEM:WINDOWS")
#pragma comment(linker, "/ENTRY:mainCRTStartup")
#endif

/* The linker reads the options of this file only if the program uses a function of it. */
MOONBIT_FFI_EXPORT void mission_control_link_windows_subsystem(void) {}
