"""Loaded by Python at startup, only when launched via the python3 Windows shim.

Makes stdout/stderr end lines with LF (bash callers would otherwise see a stray
CR), and removes the shim's own settings so child processes start clean.
"""

import os
import sys

for _stream in (sys.stdout, sys.stderr):
    if _stream is not None:
        _stream.reconfigure(newline="\n")

os.environ.pop("MSYS2_ARG_CONV_EXCL", None)

_here = os.path.normcase(os.path.dirname(os.path.abspath(__file__)))
_rest = [
    p
    for p in os.environ.get("PYTHONPATH", "").split(os.pathsep)
    if p and os.path.normcase(os.path.abspath(p)) != _here
]
if _rest:
    os.environ["PYTHONPATH"] = os.pathsep.join(_rest)
else:
    os.environ.pop("PYTHONPATH", None)
