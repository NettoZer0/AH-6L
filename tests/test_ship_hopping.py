"""Check the shipped multiplayer mission and its embedded race script offline."""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import subprocess
import unittest
import zipfile

ROOT = Path(__file__).resolve().parents[1]
MISSION = 'Missions/EN/Single/ah6l_marianas_modern_ship_hopping_MP.miz'


class ShipHoppingTests(unittest.TestCase):
    def test_mission_browser_and_packaging(self):
        packaged = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        self.assertIn(MISSION, packaged)
        self.assertEqual({n for n in packaged if n.endswith('.miz')},
                         {p.relative_to(ROOT).as_posix() for p in (ROOT/'Missions').rglob('*.miz')})
        quick = ROOT/'Missions/EN/QuickStart/quickstart.lua'
        self.assertNotIn(Path(MISSION).name, quick.read_text())
        with zipfile.ZipFile(ROOT/MISSION) as archive:
            self.assertIsNone(archive.testzip())
            self.assertEqual(archive.read('theatre'), b'MarianaIslands')
            self.assertEqual(archive.read('mission').count(b'{AH6L_LAU68_M156_WHITE}'), 2)
            self.assertIn(b'Marianas (Modern) - Ship Hopping MP',
                          archive.read('l10n/DEFAULT/dictionary'))
            self.assertIn(b'AH6L_ShipHopping.lua', archive.read('l10n/DEFAULT/mapResource'))

    def test_restart_during_welcome_and_after_scoring(self):
        with zipfile.ZipFile(ROOT/MISSION) as archive:
            script = archive.read('l10n/DEFAULT/AH6L_ShipHopping.lua').decode('utf-8')
        test = ROOT/'tests/ship_hopping_tests.lua'
        lua = os.environ.get('AH6L_TEST_LUA') or next(
            (p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, str(test)], input=script.encode(), check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            LuaRuntime().execute(test.read_text(encoding='utf-8'), script)
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or lupa for the multiplayer race test')
