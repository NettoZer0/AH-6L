"""Scratchpad workflows and real cockpit Lua under mocked DCS boundaries.

Offline checks do not establish native input delivery or rendered/VR legibility.
"""
import importlib.util
import json
import os
from pathlib import Path
import shutil
import struct
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class MFKChecks(unittest.TestCase):
    def run_lua(self, name):
        lua = os.environ.get('AH6L_TEST_LUA')
        if not lua:
            lua = next((p for n in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(n))), None)
        if lua:
            subprocess.run([lua, 'tests/'+name], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests'/name).read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa to execute MFK checks')

    def test_runtime_manifest_and_single_availability_owners(self):
        names = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        self.assertIn('Cockpit/Scripts/Modern/scratchpad.lua', names)
        nav = (ROOT/'Cockpit/Scripts/Modern/nav_device.lua').read_text()
        self.assertNotIn("set('AH6LMFK_AVAILABLE'", nav)
        self.assertIn("set('AH6LMFK_SCRATCH_AVAILABLE'", nav)

    def test_scratchpad_field_and_filter_workflows(self):
        self.run_lua('mfk_workflow_tests.lua')

    def test_beacons_shared_route_and_chart_grid(self):
        self.run_lua('avionics_navigation_tests.lua')

    def test_engine_oil_pressure_alert_and_actual_pressure_readout(self):
        self.run_lua('oil_pressure_tests.lua')

    def test_electrical_and_transmission_monitors(self):
        self.run_lua('systems_monitor_tests.lua')

    def test_fuel_pump_selector_binding_and_mfd_routing(self):
        self.run_lua('fuel_system_tests.lua')

    def test_actual_keypad_nav_and_clipboard_devices(self):
        self.run_lua('mfk_device_tests.lua')

    def test_loadout_permissions_and_rearm(self):
        self.run_lua('avionics_kit_tests.lua')

    def test_kit_models_toggle_visibility_at_fixed_mounts(self):
        names = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        self.assertIn('MFD10RuntimeAssets/UI/AvionicsKit.png', names)
        models = [n for n in names if n.endswith('.edm') and n.startswith(('MFD10RuntimeAssets/', 'MFKRuntimeAssets/'))]
        self.assertEqual(len(models), 3)
        for path in models:
            data = (ROOT/path).read_bytes()
            pool = data[9:9+struct.unpack_from('<I', data, 5)[0]].split(b'\0')
            self.assertIn(b'model::ArgVisibilityNode', pool)
            start = data.index(b'v_AH6L_AvionicsKit') + 30
            arg, count, lo, hi = struct.unpack_from('<IIdd', data, start)
            self.assertEqual((arg, count), (928, 1))
            self.assertTrue(0 < lo < 1 < hi)
            self.assertNotIn(b'al_AH6L_AvionicsKit', data)
            self.assertEqual(data.count(b'_PNT_'), 44 if path.startswith('MFK') else 23)

    def test_both_heads_all_page_drawing_contracts(self):
        self.run_lua('mfk_drawing_tests.lua')


if __name__ == '__main__':
    unittest.main()
