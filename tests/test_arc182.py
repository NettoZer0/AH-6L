"""Actual ARC-182 Lua controller with mocked host; not native radio acceptance."""
import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ARC182Checks(unittest.TestCase):
    def test_lua_startup_tuning_guard_and_presets(self):
        lua = os.environ.get('AH6L_TEST_LUA')
        if not lua:
            lua = next((p for name in ('lua5.1', 'luajit', 'lua')
                        if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/arc182_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/arc182_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa to execute ARC-182 tests')


if __name__ == '__main__':
    unittest.main()
