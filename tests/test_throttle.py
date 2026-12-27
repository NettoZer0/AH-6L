"""Actual Lua throttle input tests with mocked host; not simulator acceptance."""
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ThrottleInputChecks(unittest.TestCase):
    def test_actual_lua_controller_helper_and_profiles(self):
        lua = os.environ.get('AH6L_TEST_LUA') or next(
            (p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if lua:
            subprocess.run([lua, 'tests/throttle_tests.lua'], cwd=ROOT, check=True)
        elif importlib.util.find_spec('lupa'):
            from lupa.lua51 import LuaRuntime
            runtime = LuaRuntime()
            runtime.globals().AH6L_TEST_ROOT = ROOT.as_posix()+'/'
            runtime.execute((ROOT/'tests/throttle_tests.lua').read_text())
        else:
            self.skipTest('Install Lua 5.1/LuaJIT or optional lupa for throttle tests')

    def test_new_controller_is_selected_for_runtime(self):
        runtime = json.loads((ROOT/'Build/runtime.json').read_text())['files']
        self.assertEqual(runtime.count('Cockpit/Scripts/Systems/ThrottleInput.lua'), 1)

    def test_new_keys_append_without_renumbering_legacy_or_native_commands(self):
        lua = (ROOT/'Cockpit/Scripts/command_defs.lua').read_text()
        keys = re.findall(r'^\s*(\w+)\s*=\s*counter\(\)', lua.split('count = 3020')[0], re.M)
        self.assertEqual(keys[19], 'throttleAxis')
        self.assertEqual(keys[26:], ['RotorBrakeToggle', 'throttleCutoffAxis', 'ThrottleCutoffHold',
                                    'ThrottleCutoffBypass', 'ToggleCockpitCrew'])
        # Restore hold at its original slot; retire bypass without reusing its ID.
        helper = (ROOT/'Cockpit/Scripts/Systems/EFM_Helper.lua').read_text()
        self.assertIn('Keys.ThrottleCutoffHold', helper)
        self.assertNotIn('Keys.ThrottleCutoffBypass', helper)
        self.assertIn('function control.hold', (ROOT/'Cockpit/Scripts/Systems/ThrottleInput.lua').read_text())
        self.assertNotIn('function control.toggleBypass', (ROOT/'Cockpit/Scripts/Systems/ThrottleInput.lua').read_text())
        commands = re.findall(r'^\s*(\w+)\s*=\s*counter\(\)', lua.split('count = 3020')[1], re.M)
        self.assertEqual(commands[:3], ['starterButton', 'throttleIdleCutoff', 'throttle'])
        self.assertEqual(commands[124:128], ['ARC210_squelch', 'P_N2GovTrim', 'CP_N2GovTrim', 'ReignitionTest'])

    def test_detent_option_has_default_and_dialog_widget(self):
        options = (ROOT/'Options/optionsDb.lua').read_text()
        dialog = (ROOT/'Options/options.dlg').read_text()
        self.assertIn('throttleCutoffIdlePosition = DbOption.new():setValue(37.5):editbox()', options)
        self.assertIn('["throttleCutoffIdlePositionEditBox"]', dialog)
        self.assertIn('Only for Throttle including cutoff', dialog)
        self.assertIn('default 37.5%', dialog)
        self.assertIn('Invalid values use 37.5%', dialog)


if __name__ == '__main__':
    unittest.main()
