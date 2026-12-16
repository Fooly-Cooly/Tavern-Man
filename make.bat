@ECHO OFF
SETLOCAL

:: 1. Locate AutoHotkey Installation Path
FOR /f "tokens=2*" %%A IN ('REG QUERY "HKEY_LOCAL_MACHINE\SOFTWARE\AutoHotkey" /v InstallDir 2^>nul') DO ( SET "AHKPath=%%B" )
IF NOT DEFINED AHKPath SET "AHKPath=C:\Program Files\AutoHotkey"

SET "COMPILER=%AHKPath%\Compiler\Ahk2exe.exe"
SET "V2_BASE=%AHKPath%\v2\AutoHotkey64.exe"
SET "SCRIPT_FILE=Tavern-Man.ahk"
SET "OUT_DIR=bin"
SET "OUT_FILE=%OUT_DIR%\Tavern-Man.exe"

SET "ICON="
IF EXIST "assets\icon.ico" SET "ICON=/ICON assets\icon.ico"

ECHO =======================================================
ECHO   Tavern-Man Compiler (AutoHotkey v2)
ECHO =======================================================
ECHO.

IF NOT EXIST "%COMPILER%" (
    ECHO [ERROR] Ahk2exe.exe not found at: "%COMPILER%"
    PAUSE
    EXIT /B 1
)

IF NOT EXIST "%V2_BASE%" (
    ECHO [ERROR] AutoHotkey v2 base not found at: "%V2_BASE%"
    PAUSE
    EXIT /B 1
)

IF NOT EXIST "%SCRIPT_FILE%" (
    ECHO [ERROR] Source script not found: "%SCRIPT_FILE%"
    PAUSE
    EXIT /B 1
)

IF NOT EXIST "%OUT_DIR%" MKDIR "%OUT_DIR%"

ECHO Compiling %SCRIPT_FILE% to %OUT_FILE%...
"%COMPILER%" /in "%SCRIPT_FILE%" /out "%OUT_FILE%" %ICON% /base "%V2_BASE%" /silent
IF %ERRORLEVEL% EQU 0 (
    ECHO [SUCCESS] Compiled %OUT_FILE%
) ELSE (
    ECHO [ERROR] Failed to compile %SCRIPT_FILE%
    PAUSE
    EXIT /B 1
)

ECHO -------------------------------------------------------
PAUSE
