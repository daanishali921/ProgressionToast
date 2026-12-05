"""Run the ProgressionToast test suite with Lua 5.1 (pip install lupa)."""
import os, sys
from lupa import lua51

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.join(here, "..", "ProgressionToast")
lua = lua51.LuaRuntime(unpack_returned_tuples=True)
lua.execute(open(os.path.join(here, "wowmock.lua"), encoding="utf-8").read())
ok = lua.eval("loadfile")(os.path.join(here, "run_tests.lua"))
sys.exit(0 if ok(root) is not False else 1)
