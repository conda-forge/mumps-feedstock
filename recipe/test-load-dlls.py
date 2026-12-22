"""Load the MUMPS DLLs using only what the package itself depends on."""

import ctypes
import os

bindir = os.path.join(os.environ["PREFIX"], "Library", "bin")
os.add_dll_directory(bindir)
for arith in "sdcz":
    ctypes.WinDLL(os.path.join(bindir, arith + "mumps.dll"))
    print("loaded %smumps.dll" % arith)
