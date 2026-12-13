/* The checkout's Git common directory survives branch changes and repacks.
 * A new directory at the same path must not inherit a registration. */
#include "moonbit.h"
#include <stdint.h>
#include <string.h>
#ifdef _WIN32
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#else
#include <sys/stat.h>
#endif

MOONBIT_FFI_EXPORT int32_t mission_control_store_identity(const char *path, unsigned char *out) {
    uint64_t device, file;
#ifdef _WIN32
    int length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, NULL, 0);
    if (length <= 0) return 0;
    wchar_t *wide = HeapAlloc(GetProcessHeap(), 0, length * sizeof(wchar_t));
    if (!wide) return 0;
    if (!MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, wide, length)) {
        HeapFree(GetProcessHeap(), 0, wide);
        return 0;
    }
    HANDLE handle = CreateFileW(wide, FILE_READ_ATTRIBUTES,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
        OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
    HeapFree(GetProcessHeap(), 0, wide);
    if (handle == INVALID_HANDLE_VALUE) return 0;
    BY_HANDLE_FILE_INFORMATION info;
    BOOL ok = GetFileInformationByHandle(handle, &info);
    CloseHandle(handle);
    if (!ok || !(info.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY)) return 0;
    device = info.dwVolumeSerialNumber;
    file = ((uint64_t)info.nFileIndexHigh << 32) | info.nFileIndexLow;
#else
    struct stat info;
    if (stat(path, &info) != 0 || !S_ISDIR(info.st_mode)) return 0;
    device = info.st_dev;
    file = info.st_ino;
#endif
    for (int i = 0; i < 8; ++i) {
        out[i] = (unsigned char)(device >> (i * 8));
        out[8+i] = (unsigned char)(file >> (i * 8));
    }
    return 1;
}
