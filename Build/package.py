"""Package only the verified AH-6L runtime; native source stays internal.

The approval-gated entry point is trial.py. This lower-level tool does not grant
flight acceptance, distribution rights or permission to publish.
"""
import argparse
import hashlib
from pathlib import Path
import uuid
import zipfile

from assemble import linked, safe_output, sha
from build import output_root
from native_bundle import CONTRACT, SOURCE, DLLS, read_json, safe_name, unlinked_file, validate_source


def runtime_name(name):
    """Fail closed if internal handoff/development files enter a runtime receipt."""
    name = safe_name(name)
    if any(part.casefold() in ('source', 'build', 'assets', 'tests', '.git',
                               'thirdparty', '__pycache__') for part in name.split('/')):
        raise ValueError('Development file selected for runtime: '+name)
    if name.split('/')[-1].casefold() in (SOURCE.casefold(), 'native-bundle.json',
                                          'source-manifest.json'):
        raise ValueError('Internal native artifact selected for runtime: '+name)
    return name


def runtime_inventory(directory):
    """Inventory without following links/junctions, including directory entries."""
    if any(linked(p) for p in (directory, *directory.parents)) or not directory.is_dir():
        raise ValueError('Missing or linked runtime refused')
    hashes, folded, pending = {}, set(), [directory]
    while pending:
        for path in pending.pop().iterdir():
            if linked(path):
                raise ValueError('Linked runtime refused')
            name = runtime_name(path.relative_to(directory).as_posix())
            if name.casefold() in folded:
                raise ValueError('Runtime path collision')
            folded.add(name.casefold())
            if path.is_dir():
                pending.append(path)
            elif path.is_file():
                hashes[name] = sha(path)
            else:
                raise ValueError('Non-regular runtime file refused')
    return hashes


def package(receipt_path, output):
    output = safe_output(output)
    if output.suffix.lower() != '.zip' or output.exists() or output.with_name(output.name+'.sha256').exists():
        raise ValueError('Choose a fresh .zip output path')
    spec = read_json(unlinked_file(receipt_path))
    if spec.get('schema') != 2 or spec.get('module') != 'AH-6L':
        raise ValueError('Unsupported assembly receipt')
    for name in spec['sha256']:
        runtime_name(name)
    # Validate confidential provenance locally, but never copy any of it into
    # the runtime ZIP. Source retention and source disclosure are separate.
    source = unlinked_file(Path(spec['corresponding_source']['path']))
    manifest = unlinked_file(Path(spec['native_bundle']['path']))
    if sha(source) != spec['corresponding_source']['sha256'] or sha(manifest) != spec['native_bundle']['manifest_sha256']:
        raise ValueError('Staged native source/manifest changed')
    native = read_json(manifest)
    if native.get('schema') != 1 or native.get('contract') != CONTRACT:
        raise ValueError('Unsupported native bundle contract; assemble a current bundle')
    if native['configuration'] != spec['configuration'] or native['sha256'][SOURCE] != sha(source):
        raise ValueError('Staged native provenance mismatch')
    if any(spec['sha256'].get('bin/'+n) != native['sha256']['bin/'+n] for n in DLLS):
        raise ValueError('Staged native binary mismatch')
    validate_source(source, native['provenance']['source_tree_sha256'])
    directory = Path(spec['directory']).absolute()
    if output.is_relative_to(directory.resolve()):
        raise ValueError('Output must not be inside the runtime')
    actual = runtime_inventory(directory)
    if actual != spec['sha256']:
        raise ValueError('Assembled module changed; rebuild before packaging')
    output.parent.mkdir(parents=True, exist_ok=True)
    temporary = output.with_name(output.name+'.'+uuid.uuid4().hex+'.tmp')
    expected = {'AH-6L/'+name: pin for name, pin in actual.items()}
    with zipfile.ZipFile(temporary, 'x', zipfile.ZIP_DEFLATED, compresslevel=6) as archive:
        for name in sorted(actual):
            archive.write(unlinked_file(directory/name), 'AH-6L/'+name)
    with zipfile.ZipFile(temporary) as archive:
        if set(archive.namelist()) != set(expected) or len(archive.namelist()) != len(expected):
            raise ValueError('ZIP membership mismatch')
        for name, pin in expected.items():
            with archive.open(name) as stream:
                if hashlib.file_digest(stream, 'sha256').hexdigest() != pin:
                    raise ValueError('ZIP payload mismatch: '+name)
    if runtime_inventory(directory) != actual:
        raise ValueError('Runtime changed while packaging')
    if sha(source) != spec['corresponding_source']['sha256'] or sha(manifest) != spec['native_bundle']['manifest_sha256']:
        raise ValueError('Native source/manifest changed during packaging')
    if output.exists() or output.with_name(output.name+'.sha256').exists():
        raise ValueError('Choose a fresh .zip output path')
    temporary.rename(output)
    with output.with_name(output.name+'.sha256').open('x', encoding='ascii', newline='\n') as stream:
        stream.write(sha(output)+'  '+output.name+'\n')
    print('Verified runtime-only ZIP (AH-6L/ exactly matches the selected candidate): '+str(output))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--configuration', choices=('Release', 'Debug'), default='Release')
    parser.add_argument('--output', required=True, type=Path)
    args = parser.parse_args()
    package(output_root()/'native/stage'/args.configuration/'latest.json', args.output)
