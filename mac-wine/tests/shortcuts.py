"""Check shipped key targets against the real GPUI action table and Mac helper."""
from pathlib import Path
import json
import re

mac = Path(__file__).resolve().parents[1]
defaults = json.loads((mac / 'Glint-Keys.json').read_text())
launcher = (mac / 'main.swift').read_text()
actions = (mac.parent / 'crates/glint-kit/src/actions.rs').read_text()
bindings = set(re.findall(r'bind!\(\s*"([^"]+)"', actions))
native = {
    'copy-other': 'ctrl+shift+f8',
    'move-other': 'ctrl+shift+f9',
    'trash': 'delete',
    'cut-files': 'ctrl+x',
    'copy-files': 'ctrl+c',
    'paste-files': 'ctrl+v',
    'open-mac': 'ctrl+shift+f10',
    'reveal': 'ctrl+shift+f10',
    'copy-path': 'ctrl+shift+f10',
}
for key, action in defaults.items():
    if action in {'close-window', 'folder-picker', 'go-home'}:
        assert f'case "{action}"' in launcher, (key, action)
        continue
    target = native.get(action, action)
    if action in native:
        assert f'"{target}"' in launcher and f'"{action}"' in launcher, (key, action)
    assert target.replace('+', '-') in bindings, (key, action, target)
print('PASS default command targets', len(defaults))
