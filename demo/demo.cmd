@rem Runs the guided demo in Git's bash. Start it from Command Prompt.
@setlocal
@set "AGENCY_TOOL=%~dp0demo.sh"
@"%~dp0..\agency\tools\lib\_git-bash.cmd" %*
