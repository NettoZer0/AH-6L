"""Integration/source-selection contracts; C++ policy tests run in MathTests."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


class DamagePolicyChecks(unittest.TestCase):
    def test_rotor_policy_uses_actual_nr_once_per_substep_without_new_speed_guard(self):
        aero = (ROOT/'Source/FlightModel/FlightModel/Aero.cpp').read_text()
        self.assertEqual(aero.count('p_Damage->updateShaftOverspeed('), 1)
        self.assertIn('p_Damage->updateShaftOverspeed(dt, Omega / OmegaT * 100.0, getN2PCT(),', aero)
        self.assertLess(aero.index('Omega = limit(drivetrain.rotorSpeed, 0.0, OmegaT * 1.2)'),
                        aero.index('p_Damage->updateShaftOverspeed('))
        damage = (ROOT/'Source/FlightModel/Systems/Damage.h').read_text()
        route = damage.split('void updateShaftOverspeed', 1)[1].split('void updateEngineAbuse', 1)[0]
        self.assertIn('AH6L_DAMAGE_CAUSES_CANDIDATE', route)
        self.assertNotIn('forceDriveDisconnect', route)
        self.assertIn('engineAbuse.updateTurbine(dt, n2Pct, isImmortal)', route)
        self.assertIn('components.applyDriveOverspeed(dose, transmittedTorqueNm)', route)
        self.assertIn('policy.automaticOvertorqueFailure=true', damage)

    def test_policy_checks_are_selected_by_project_and_generator(self):
        project = (ROOT/'tests/MathTests.vcxproj').read_text()
        generator = (ROOT/'Build/generate_projects.py').read_text()
        self.assertIn('abuse_tests.cpp', project)
        self.assertIn('tests/abuse_tests.cpp', generator)
        runner = (ROOT/'tests/math_tests.cpp').read_text()
        for name in ('abuseTests();', 'damagePolicyIntegrationTests();'):
            self.assertIn(name, runner)


if __name__ == '__main__':
    unittest.main()
