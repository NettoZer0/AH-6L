"""Selected beta metadata/assets only; never native collision/flight acceptance."""
import hashlib
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


class ReleaseCandidateChecks(unittest.TestCase):
    def test_version_and_release_notes_agree(self):
        version = '0.6.0-ah6l'
        self.assertIn(f'version         = "{version}"', (ROOT/'entry.lua').read_text())
        path = 'Doc/ReleaseNotes-v0.6.0.md'
        readme = (ROOT/'README.md').read_text(encoding='utf-8')
        self.assertIn(version, readme)
        self.assertIn(f']({path})', readme)
        notes = (ROOT/path).read_text(encoding='utf-8')
        self.assertIn('# AH-6L v0.6.0 release notes', notes)
        self.assertIn(version, notes)
        self.assertIn('CallSimon', notes)
        self.assertIn('https://www.youtube.com/watch?v=5btE8HVfZ_8', notes)

    def test_previous_release_notes_retain_their_historical_scope(self):
        notes = (ROOT/'Doc/ReleaseNotes-v0.5.0.md').read_text(encoding='utf-8')
        self.assertIn('# AH-6L v0.5.0 release notes', notes)
        self.assertIn('0.5.0-ah6l', notes)

        notes = (ROOT/'Doc/ReleaseNotes-v0.4.0.md').read_text(encoding='utf-8')
        self.assertIn('v0.4.0 — The Night Update', notes)
        self.assertIn('0.4.0-ah6l', notes)

        notes = (ROOT/'Doc/ReleaseNotes-v0.3.0.md').read_text()
        self.assertIn('v0.3.0 beta', notes)
        self.assertIn('0.3.0-rc.1-ah6l', notes)
        self.assertIn('not a published release', notes)
        self.assertIn('Both-skid loss', notes)
        self.assertIn('ElectricalConsumption.md', notes)
        self.assertIn('Throttle Idle Stop - Hold', notes)
        self.assertIn('ATC/AI Radio Menu - Selected ICS Radio', notes)
        self.assertIn('distribution-rights solution', notes)

        notes = (ROOT/'Doc/ReleaseNotes-v0.2.1.md').read_text()
        self.assertIn('v0.2.1 beta', notes)
        self.assertIn('251.000 MHz AM', notes)
        self.assertIn('-2.5 degrees effective incidence', notes)
        self.assertIn('Both-skid loss', notes)
        self.assertIn('Beta software', notes)

    def test_selected_collision_is_full_anatomical_candidate_not_removal_probe(self):
        manifest = json.loads((ROOT/'Shapes/AH-6L_Collision.provenance.json').read_text())
        path = ROOT/manifest['asset']
        self.assertEqual(hashlib.sha256(path.read_bytes()).hexdigest(), manifest['sha256'])
        self.assertEqual(manifest['sha256'], '5b4225c5721795a940aa4c331d60aba7c7733d09b09549acc191212d60f614f1')
        self.assertTrue(manifest['contact_line_records_unchanged'])
        self.assertTrue(manifest['other_collision_records_graph_and_draw_gates_unchanged'])


if __name__ == '__main__':
    unittest.main()
