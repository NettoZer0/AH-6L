"""Runtime-only ZIP boundary and mutation guards; synthetic artifacts, no DCS."""
import hashlib
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
import zipfile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'Build'))
import assemble
import build
import native_bundle
import package
from bundle_fixture import make_bundle


class RuntimePackageChecks(unittest.TestCase):
    def setUp(self):
        directory = build.output_root()/'tests'
        directory.mkdir(parents=True, exist_ok=True)
        self.scratch = Path(tempfile.mkdtemp(prefix='runtime_package_', dir=directory))
        source = self.scratch/'source'
        (source/'Build').mkdir(parents=True)
        (source/'entry.lua').write_bytes(b'-- selected synthetic runtime\n')
        (source/'LICENSE').write_bytes(b'Retained runtime licence fixture\n')
        (source/'Build/runtime.json').write_text(json.dumps({'files': ['entry.lua', 'LICENSE']}))
        binaries = self.scratch/'bin'
        binaries.mkdir()
        (binaries/'AH6L.dll').write_bytes(b'FM binary fixture')
        self.manifest, pin = make_bundle(self.scratch/'bundle')
        with patch.object(assemble, 'ROOT', source):
            self.spec = assemble.assemble(binaries, self.scratch/'stage', self.manifest, pin)
        self.receipt = self.scratch/'stage/latest.json'
        self.runtime = Path(self.spec['directory'])
        self.output = self.scratch/'runtime.zip'

    def test_only_exact_runtime_is_archived_not_siblings_or_native_source(self):
        secret = b'PRIVATE_SENTINEL_NEVER_A_RUNTIME_PAYLOAD'
        (self.runtime.parent/'private.cpp').write_bytes(secret)
        (self.runtime.parent/'approval.json').write_bytes(secret)
        package.package(self.receipt, self.output)
        with zipfile.ZipFile(self.output) as archive:
            self.assertEqual(set(archive.namelist()), {'AH-6L/'+n for n in self.spec['sha256']})
            self.assertEqual({n.split('/')[0] for n in archive.namelist()}, {'AH-6L'})
            for name, pin in self.spec['sha256'].items():
                data = archive.read('AH-6L/'+name)
                self.assertEqual(data, (self.runtime/name).read_bytes())
                self.assertEqual(hashlib.sha256(data).hexdigest(), pin)
                self.assertNotIn(secret, data)
            self.assertFalse(any('synthetic source fixture' in archive.read(n).decode(errors='ignore')
                                 for n in archive.namelist()))
        self.assertEqual(self.output.with_name(self.output.name+'.sha256').read_text(),
                         assemble.sha(self.output)+'  '+self.output.name+'\n')
        self.assertTrue(Path(self.spec['corresponding_source']['path']).is_file())

    def test_unselected_installed_or_staged_files_are_not_silently_filtered(self):
        (self.runtime/'unknown.txt').write_text('unreviewed file')
        with self.assertRaisesRegex(ValueError, 'module changed'):
            package.package(self.receipt, self.output)
        self.assertFalse(self.output.exists())

    def test_internal_source_or_development_paths_are_refused_even_if_receipt_lists_them(self):
        for name in ['Source/private.cpp', 'build/private.txt', 'bin/native-bundle.json',
                     native_bundle.SOURCE, 'source-manifest.json', '../escape', 'bin\\private.cpp']:
            with self.subTest(name=name):
                spec = dict(self.spec, sha256=dict(self.spec['sha256'], **{name: 'a'*64}))
                self.receipt.write_text(json.dumps(spec))
                with self.assertRaises(ValueError):
                    package.package(self.receipt, self.output)
                self.assertFalse(self.output.exists())

    def test_runtime_change_during_zip_creation_cannot_produce_final_output(self):
        write = zipfile.ZipFile.write
        def mutate(archive, filename, *args, **kwargs):
            result = write(archive, filename, *args, **kwargs)
            (self.runtime/'entry.lua').write_bytes(b'concurrent runtime change')
            return result
        with patch.object(zipfile.ZipFile, 'write', mutate):
            with self.assertRaisesRegex(ValueError, 'changed while packaging|payload mismatch'):
                package.package(self.receipt, self.output)
        self.assertFalse(self.output.exists())
        self.assertFalse(self.output.with_name(self.output.name+'.sha256').exists())

    def test_linked_runtime_entry_is_refused_before_archive_creation(self):
        linked = package.linked
        with patch.object(package, 'linked', side_effect=lambda p: p == self.runtime/'entry.lua' or linked(p)):
            with self.assertRaisesRegex(ValueError, 'Linked runtime'):
                package.package(self.receipt, self.output)
        self.assertFalse(self.output.exists())

    def test_zip_or_checksum_collision_does_not_overwrite_existing_bytes(self):
        for suffix in ['', '.sha256']:
            path = self.output.with_name(self.output.name+suffix)
            path.write_bytes(b'preserve existing artifact')
            with self.assertRaisesRegex(ValueError, 'fresh .zip'):
                package.package(self.receipt, self.output)
            self.assertEqual(path.read_bytes(), b'preserve existing artifact')
            path.rename(path.with_name(path.name+'.preserved'))

    def test_output_inside_runtime_is_refused(self):
        with self.assertRaisesRegex(ValueError, 'inside the runtime'):
            package.package(self.receipt, self.runtime/'bad.zip')
        self.assertFalse((self.runtime/'bad.zip').exists())


if __name__ == '__main__':
    unittest.main()
