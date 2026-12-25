"""Run from the HorizonOS root with Python and Lupa installed."""
from pathlib import Path
import sys

if sys.argv[1:] == ["5.3"]:
    from lupa.lua53 import LuaRuntime
elif sys.argv[1:] in ([], ["5.2"]):
    from lupa.lua52 import LuaRuntime
else:
    raise SystemExit("Usage: python tests/run.py [5.2|5.3]")

lua = LuaRuntime()
paths = sorted(p for p in Path(".").rglob("*.lua") if not p.parts[0].startswith("."))
for path in paths:
    lua.compile(path.read_bytes(), name=str(path))
print(f"{lua.eval('_VERSION')} syntax OK ({len(paths)} files)", flush=True)
lua.globals().sources = lua.table_from({
    "/" + p.as_posix(): p.read_bytes() for p in paths if p.parts[0] != "tests"
})
lua.execute(Path("tests/core.lua").read_bytes())
