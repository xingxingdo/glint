"""Build the Mac component archive. Only explicitly named files can be included."""
import argparse
import hashlib
import json
from pathlib import Path
import plistlib
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

here = Path(__file__).resolve().parent
repo = here.parent


def package(app, runtime, destination):
    info = plistlib.loads((app / 'Contents/Info.plist').read_bytes())
    version = info['CFBundleShortVersionString']
    if info['CFBundleIdentifier'] != 'io.github.xingxingdo.glintmac' or not all(
        n.isdecimal() for n in version.split('.')
    ):
        raise ValueError('Expected a production Glint Mac app')
    subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)], check=True)
    prefix = 'Glint-Mac-' + version
    files = {}
    for name in ('LICENSE', 'THIRD_PARTY_CRATES.md', 'THIRD_PARTY_LICENSES.md'):
        files[name] = repo / name
    for name in ('SETUP.md', 'HUONG-DAN.md', 'TESTING.md', 'mac-profile.py'):
        files[name] = here / name
    for name in ('Info.plist', 'MacOS/GlintMac', 'Resources/AppIcon.icns',
                 'Resources/LICENSE', '_CodeSignature/CodeResources'):
        files['Glint Mac.app/Contents/' + name] = app / 'Contents' / name
    for name in ('env.sh', 'start-original.sh', 'start-media-1.0.6.sh', 'Glint-Keys.json'):
        # Ship repository defaults even when a user has customized their copy.
        files['runtime/' + name] = here / name
    for name in ('selection.exe', 'window-state.exe', 'original/Glint-media-1.0.6.exe',
                 'original/cldapi.dll', 'original/icuuc.dll', 'original/directmanipulation.dll',
                 'original/dwrite.dll', 'original/fd.exe', 'original/rg.exe', 'original/.portable'):
        files['runtime/' + name] = runtime / name

    if json.loads((here / 'Glint-Keys.json').read_text())['cmd+m'] != 'move-other':
        raise ValueError('Expected Mac shortcut defaults')
    target = destination / (prefix + '-components.zip')
    hashes = []

    def write(name, data, executable=False):
        entry = ZipInfo(prefix + '/' + name)
        entry.create_system = 3
        entry.external_attr = (0o100755 if executable else 0o100644) << 16
        archive.writestr(entry, data, compress_type=ZIP_DEFLATED)

    with ZipFile(target, 'x') as archive:
        for name, path in sorted(files.items()):
            if not path.is_file() or path.is_symlink():
                raise ValueError('Expected regular file: ' + str(path))
            content = path.read_bytes()
            if str(Path.home()).encode() in content or str(repo).encode() in content:
                raise ValueError('Local path in ' + name)
            hashes.append(hashlib.sha256(content).hexdigest() + '  ' + name + '\n')
            write(name, content, name.endswith(('/GlintMac', '.exe', '.dll', '.sh')))
        write('SHA256SUMS', ''.join(hashes).encode())
    print(target)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('app', type=Path)
    parser.add_argument('runtime', type=Path)
    parser.add_argument('destination', type=Path)
    args = parser.parse_args()
    package(args.app, args.runtime, args.destination)
