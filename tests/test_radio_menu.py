"""Aircraft-specific AI menu bindings, not native voice or DCS menu acceptance."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class RadioMenuChecks(unittest.TestCase):
    def test_actual_profiles_and_existing_menu_routing(self):
        lua = os.environ.get('AH6L_TEST_LUA') or next(
            (p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/radio_menu_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/radio_menu_tests.lua').read_text(encoding='utf-8'))
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa for radio-menu checks')

    def test_runtime_and_documented_ai_voice_boundary(self):
        runtime = json.loads((ROOT/'Build/runtime.json').read_text(encoding='utf-8'))['files']
        self.assertIn('Cockpit/Scripts/Radios/Stock/bindings.lua', runtime)
        self.assertIn('Input/keyboard/default.lua', runtime)
        docs = (ROOT/'Doc/Communications.md').read_text(encoding='utf-8')
        self.assertIn('RAlt + `\\`', docs)
        self.assertIn('AI menu is not microphone PTT', docs)
        self.assertIn('Easy Comms OFF and ON', docs)
        self.assertIn('Doc/Communications.md', (ROOT/'README.md').read_text(encoding='utf-8'))


if __name__ == '__main__':
    unittest.main()
