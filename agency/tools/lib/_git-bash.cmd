@echo off
rem Runs %AGENCY_TOOL% (a bash script) in Git for Windows' bash, so the framework
rem can be used from Command Prompt without opening Git Bash.
rem
rem Never falls back to a bare "bash": on Windows that is usually WSL, which has
rem its own file system and none of the tools installed here.
setlocal EnableExtensions DisableDelayedExpansion

set "GIT_BASH="
if defined CLAUDE_CODE_GIT_BASH_PATH if exist "%CLAUDE_CODE_GIT_BASH_PATH%" set "GIT_BASH=%CLAUDE_CODE_GIT_BASH_PATH%"
if not defined GIT_BASH for /f "delims=" %%G in ('where git.exe 2^>nul') do for %%D in ("%%~dpG..\bin\bash.exe" "%%~dpG..\..\bin\bash.exe") do if not defined GIT_BASH if exist "%%~fD" set "GIT_BASH=%%~fD"
for %%D in ("%ProgramFiles%\Git\bin\bash.exe" "%LocalAppData%\Programs\Git\bin\bash.exe") do if not defined GIT_BASH if exist "%%~fD" set "GIT_BASH=%%~fD"

if not defined GIT_BASH (
    echo Git for Windows was not found. Install it from https://git-scm.com/download/win 1>&2
    echo If it is installed somewhere unusual, set CLAUDE_CODE_GIT_BASH_PATH to its bin\bash.exe. 1>&2
    exit /b 1
)

rem The tools find their own folder with dirname, which needs forward slashes.
"%GIT_BASH%" "%AGENCY_TOOL:\=/%" %*
exit /b %ERRORLEVEL%
