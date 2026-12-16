"""Compact thermal calibration contracts; numerical integration is tested in C++."""
import importlib.util
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('thermal_calibration', ROOT/'Build/calibrate_engine_thermal.py')
calibration = importlib.util.module_from_spec(spec)
spec.loader.exec_module(calibration)


class EngineThermalChecks(unittest.TestCase):
    def test_held_out_specification_points_without_runtime_interpolation(self):
        data = json.loads((ROOT/'tests/data/engine_thermal_calibration.json').read_text())
        report = calibration.assess(data['rows'], calibration.coefficients())
        self.assertEqual(report['fit']['points'], 36)
        self.assertEqual(report['holdout']['points'], 9)
        for split in report.values():
            self.assertLess(split['rms_c'], 6)
            self.assertLess(split['maximum_abs_c'], 12)
        engine = (ROOT/'Source/FlightModel/Systems/Engine.h').read_text()
        model = (ROOT/'Source/FlightModel/Systems/EngineThermal.h').read_text()
        self.assertNotIn('C30::tot(', engine)
        self.assertNotIn('C30Data', model)
        self.assertNotIn('TOTcmd', engine)

    def test_new_numerical_suite_is_registered(self):
        self.assertIn('engine_thermal_tests.cpp', (ROOT/'tests/MathTests.vcxproj').read_text())
        self.assertIn('tests/engine_thermal_tests.cpp', (ROOT/'Build/generate_projects.py').read_text())
        self.assertIn('engineThermalTests();', (ROOT/'tests/math_tests.cpp').read_text())


if __name__ == '__main__':
    unittest.main()
