"""Check both Instant Action courses without loading DCS."""
import importlib.util
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import unittest
import zipfile


ROOT = Path(__file__).resolve().parents[1]
QUICK = ROOT / 'Missions/EN/QuickStart'
COURSES = {terrain: QUICK / f'ah6l_practice_course_{terrain.lower()}.miz'
           for terrain in ('Caucasus', 'Nevada')}
SCRIPT = 'l10n/DEFAULT/little_bird_practice.lua'


class PracticeCourseTests(unittest.TestCase):
    def test_course_files_and_voice_resources(self):
        packaged = json.loads((ROOT / 'Build/runtime.json').read_text())['files']
        menu = (QUICK / 'quickstart.lua').read_text(encoding='utf-8')
        shared = {}
        for terrain, path in COURSES.items():
            with self.subTest(terrain=terrain), zipfile.ZipFile(path) as archive:
                self.assertEqual(menu.count(path.name), 1)
                self.assertIn(f'Practice Course - {terrain} (by CallSimon)', menu)
                self.assertIn(path.relative_to(ROOT).as_posix(), packaged)
                self.assertIsNone(archive.testzip())
                self.assertEqual(archive.read('theatre').decode(), terrain)
                self.assertEqual(len(archive.namelist()), len(set(archive.namelist())))
                brief = archive.read('l10n/DEFAULT/dictionary').decode()
                for term in ('scoring script and voiceover by CallSimon', terrain,
                             'Master Arm on SAFE', 'groundspeed', 'Trimble'):
                    self.assertIn(term, brief)
                if terrain == 'Nevada':
                    self.assertIn('https://www.youtube.com/watch?v=5btE8HVfZ_8', brief)
                resources = archive.read('l10n/DEFAULT/mapResource').decode()
                self.assertIn('little_bird_practice.lua', resources)
                script = archive.read(SCRIPT).decode()
                voice = script.split('local VOICE = {', 1)[1].split('}', 1)[0]
                clips = {name + '.ogg' for name in re.findall(r'(\w+)\s*=\s*true', voice)}
                self.assertEqual(len(clips), 28)
                self.assertEqual(clips, set(re.findall(r'"([^"]+\.ogg)"', resources)))
                for name in clips:
                    self.assertTrue(archive.read('l10n/DEFAULT/' + name).startswith(b'OggS'))
                for name in [SCRIPT, *('l10n/DEFAULT/' + n for n in clips)]:
                    data = archive.read(name)
                    self.assertEqual(shared.setdefault(name, data), data, name)

    def test_embedded_scoring_on_both_maps(self):
        test = ROOT / 'tests/practice_course_tests.lua'
        lua = os.environ.get('AH6L_TEST_LUA') or next(
            (p for name in ('lua5.1', 'luajit', 'lua') if (p := shutil.which(name))), None)
        if not lua and not importlib.util.find_spec('lupa'):
            self.skipTest('Install Lua or lupa to run the practice course scripts')
        for terrain, path in COURSES.items():
            with self.subTest(terrain=terrain), zipfile.ZipFile(path) as archive:
                # Load mission data into the mock before registering the course.
                source = archive.read('mission') + b'\n-- END MISSION DATA\n' + archive.read(SCRIPT)
                if lua:
                    subprocess.run([lua, str(test)], input=source, check=True, timeout=15)
                else:
                    from lupa.lua51 import LuaRuntime
                    LuaRuntime().execute(test.read_text(encoding='utf-8'), source)
