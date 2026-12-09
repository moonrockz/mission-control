@echo off
rem The one form of unzip that hustcer/setup-moonbit calls: unzip -qo ARCHIVE -d FOLDER.
rem The tar of Windows reads zip files, is quiet and replaces files that exist.
rem This file has no label, so it works with LF and with CRLF line ends.
setlocal
set "known="
if "%~1"=="-qo" if "%~3"=="-d" if not "%~4"=="" set "known=1"
if not defined known (
  echo unzip.cmd: only "unzip -qo ARCHIVE -d FOLDER" is supported 1>&2
  exit /b 2
)
if not exist "%~4" mkdir "%~4"
"%SystemRoot%\System32\tar.exe" -xf "%~2" -C "%~4"
exit /b %ERRORLEVEL%
