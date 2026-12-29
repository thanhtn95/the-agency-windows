@rem Command Prompt launcher: runs the tool of the same name in Git's bash.
@setlocal
@set "AGENCY_TOOL=%~dpn0"
@"%~dp0lib\_git-bash.cmd" %*
