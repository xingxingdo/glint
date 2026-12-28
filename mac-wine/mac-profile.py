"""Create a new portable Mac profile. Existing state is never replaced."""
import json
from pathlib import Path
home = Path.home()
folder = home / 'Library/Application Support/Glint Mac/original'
def z(path):
    return '<drive>' + str(path).replace('/', chr(92))
places = [home] + [home / d for d in ['Desktop','Documents','Downloads','Pictures','Music','Movies']]
pins = [z(p) for p in places + [Path('/Applications'), Path('/Volumes')]]
settings = dict(sidebarHidden=['thisPc','linux','network','recent','gallery','home','desktop',
                 'documents','downloads','pictures','music','videos','workspaces','addConnection'],
                sidebarTiles=False,folderTree=False,showPreviewPane=False,windowsPreviewers=False,
                autoUpdate=False,keepInTray=False,restoreTabs=True)
state = dict(pinned=pins,quickPins=pins,lastFolder=z(home),settings=settings,
             session=dict(dual=False,activePane=0,panes=[dict(paths=[z(home)],active=0,views=['list'])]))
profile = dict(state=state,version=0,at=dict(glint='Z:'+str(folder).replace('/',chr(92)),
               drive='Z:',home='C:'+chr(92)+'users'+chr(92)+home.name,removable=False))
with (folder/'data/state.json').open('x') as f:
    json.dump(profile,f)
