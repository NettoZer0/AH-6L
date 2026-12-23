"""Electrical distribution contracts; mocked host tests are not DCS acceptance."""
import importlib.util
import os
import re
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ElectricalChecks(unittest.TestCase):
    def test_actual_lua_equipment_power(self):
        lua = os.environ.get('AH6L_TEST_LUA') or next(
            (p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/electric_system_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/electric_system_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa for electrical tests')

    def test_generator_uses_n1_not_rotor_speed(self):
        source = (ROOT/'Source/FlightModel/AH6.cpp').read_text()
        self.assertIn('Electrics->update(dt, Engine->getN1RPM())', source)

    def test_compiled_distribution_matrix_is_in_default_test_target(self):
        self.assertIn('electric_system_tests.cpp', (ROOT/'tests/MathTests.vcxproj').read_text())
        self.assertIn('electricSystemTests();', (ROOT/'tests/math_tests.cpp').read_text())

    def test_equipment_and_breaker_catalogues_match_and_are_packaged(self):
        header = (ROOT/'Source/FlightModel/Systems/ElectricalLoads.h').read_text()
        lua = (ROOT/'Cockpit/Scripts/Systems/ElectricalCatalogue.lua').read_text()
        self.assertEqual(re.findall(r'\{"([A-Z0-9_]+)"', header),
                         re.findall(r"'([A-Z0-9_]+)'", lua.split('local M=')[0]))
        self.assertEqual(len(set(re.findall(r'\{"([A-Z0-9_]+)"', header))), 35)
        self.assertEqual(re.findall(r'\{"([A-Z0-9_]+)"', header)[34], 'AUTO_REIGN')
        for profile in ('keyboard', 'joystick'):
            self.assertIn('Systems/ElectricalCatalogue.lua', (ROOT/'Input'/profile/'default.lua').read_text())


if __name__ == '__main__':
    unittest.main()
