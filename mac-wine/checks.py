from pathlib import Path
s=Path("main.swift").read_text().split("let app=NSApplication.shared")[0]
s=s.replace('let work=fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Glint Mac")','let work=URL(fileURLWithPath:fm.currentDirectoryPath).resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)')
s=s.replace('NSPasteboard.general','privateClipboard')
s=s.replace('let fm = FileManager.default','let privateClipboard=NSPasteboard.withUniqueName()\nlet fm = FileManager.default')
s+=r'''
func tests()throws{
 try fm.createDirectory(at:stateFile.deletingLastPathComponent(),withIntermediateDirectories:true)
 defer {try? fm.removeItem(at:work); privateClipboard.releaseGlobally()}
 let a=work.appendingPathComponent("Alpha"),b=work.appendingPathComponent("Beta")
 for dir in [a,b]{try fm.createDirectory(at:dir,withIntermediateDirectories:true)}
 func save(_ src:URL,_ dst:URL,_ dual:Bool=true)throws{
 let panes=[src,dst].map{["paths":["<drive>"+$0.path.replacingOccurrences(of:"/",with:"\\")],"active":0] as [String:Any]}
 let state=["state":["session":["activePane":0,"dual":dual,"panes":panes]]]
 try JSONSerialization.data(withJSONObject:state).write(to:stateFile)
 }
 func reject(_ block:()throws->Void){do{try block();fatalError("expected refusal")}catch{}}
 let files=["Hoá đơn 01.txt","サンプル.txt","a.b.c"].map{a.appendingPathComponent($0)}
 for (i,f) in files.enumerated(){try Data([UInt8(i),42]).write(to:f)}
 try save(a,b,false)
 reject{_=try pair()}
 try save(a,a)
 reject{_=try pair()}
 try save(a,b)
 livePanes=work.appendingPathComponent("panes.json")
 reject{_=try pair()}
 let snapshotPanes=try JSONSerialization.jsonObject(with:Data(contentsOf:stateFile)) as! [String:Any]
 let live=(snapshotPanes["state"] as! [String:Any])["session"]!
 try JSONSerialization.data(withJSONObject:live).write(to:livePanes!)
 try save(b,a)
 let active=try pair()
 precondition(active[0].path==a.path && active[1].path==b.path)
 livePanes=nil
 try save(a,b)
 reject{try validate([a], [a,b])}
 reject{try validate(files,[b,a])}
 let link=a.appendingPathComponent("shortcut")
 try fm.createSymbolicLink(at:link,withDestinationURL:files[0])
 reject{try validate([link],[a,b])}
 reject{try move([files[0],files[0]],try pair())}
 let normal=Data(#"{"left":320,"top":135,"right":1460,"bottom":845,"maximized":false}"#.utf8)
 let actual:[Int32]=[320,165,1460,875,0,30]
 let snapshot=actual.withUnsafeBytes {Data($0)}
 let adjusted=restoredFrame(normal,snapshot)!
 let restored=try JSONSerialization.jsonObject(with:adjusted) as! [String:Any]
 precondition(restored["top"] as? Int == 165 && restored["bottom"] as? Int == 875)
 precondition(restoredFrame(adjusted,snapshot)==nil && restoredFrame(normal,Data())==nil)
 let temp=a.appendingPathComponent("changed.txt")
 try Data([0]).write(to:temp)
 let transfer=try Transfer([temp],b)
 try Data([0,1]).write(to:temp,options:.atomic)
 reject{try transfer.confirm([temp],b)}
 try fm.removeItem(at:temp)
 try fm.createDirectory(at:temp,withIntermediateDirectories:false)
 reject{try transfer.confirm([temp],b)}
 let original=try Transfer(files,b)
 try fm.moveItem(at:b,to:work.appendingPathComponent("old-destination"))
 try fm.createDirectory(at:b,withIntermediateDirectories:false)
 reject{try original.confirm(files,b)}
 reject{_=try shortcut("cmd++m",mac:true)}
 reject{_=try shortcut("cmd+m+",mac:true)}
 precondition(!needsMovePrompt("cmd+m") && needsMovePrompt("ctrl+m"))
 // Independent hardware-code fixtures catch transposed entries.
 let physical = Array("asdfhgzxcv bqweryt123465=97-80]ou[ip lj'k;\\,/nm. ")
 var codes=Set<UInt32>()
 for (index,c) in physical.enumerated() where c.isLetter || c.isNumber {
  let (code,mods,_)=try shortcut("cmd+"+String(c),mac:true)
  let (_,_,wire)=try shortcut("ctrl+"+String(c),mac:false)
  precondition(code==UInt32(index) && mods==UInt32(cmdKey) && wire=="100"+String(c).uppercased())
  precondition(codes.insert(code).inserted)
 }
 precondition(codes.count==36)
 for (index,key) in [122,120,99,118,96,97,98,100,101,109,103,111].enumerated() {
  let (code,_,wire)=try shortcut("f"+String(index+1),mac:true)
  precondition(Int(code)==key && wire=="000"+String(UnicodeScalar(112+index)!))
 }
 print("PASS all 36 alphanumeric keys and F1-F12 on both sides of the bridge")
 let targets=files.map{b.appendingPathComponent($0.lastPathComponent)}
 reject{try immediateMove.arm([a],[work,b])}
 try immediateMove.arm(files,[a,b])
 reject{try immediateMove.verify([a], [b.appendingPathComponent("Alpha")])}
 try immediateMove.arm(files,[a,b])
 try save(b,a)
 reject{try immediateMove.verify(files,targets)}
 try save(a,b)
 try immediateMove.arm(files,[a,b])
 reject{try immediateMove.verify(files,files)}
 try immediateMove.arm(files,[a,b])
 try immediateMove.verify(files,targets)
 try move(files,try pair(),confirm:needsMovePrompt("cmd+m"))
 try save(b,a)
 let moved=files.map{b.appendingPathComponent($0.lastPathComponent)}
 try move(moved,try pair(),confirm:false)
 try save(b,a)
 for (i,f) in files.enumerated() {
  let data=try Data(contentsOf:f)
  precondition(data == Data([UInt8(i),42]))
 }
 try Data([30]).write(to:moved[0])
 try save(a,b)
 reject{try move(files,try pair(),confirm:false)}
 reject{_=try local("C:\\ProgramData\\Microsoft")}
 reject{_=try local("Z:\\Users\\..\\etc")}
 precondition(fm.fileExists(atPath:files[0].path))
 let mac=try local("<home>\\Videos\\Demo.mov")
 precondition(mac.path==fm.homeDirectoryForCurrentUser.appendingPathComponent("Movies/Demo.mov").path)
 try fm.copyItem(at:URL(fileURLWithPath:"Glint-Keys.json"),to:config)
 let map=try mappings()
 precondition(map["cmd+t"]=="ctrl+t" && map["cmd+alt+t"]=="alt+t")
 precondition(map["cmd+shift+z"]=="ctrl+y")
 print("PASS",map.count,"shortcut mappings")
 precondition(map["cmd+m"]=="move-other" && map["ctrl+m"]=="move-other")
 try Data(#"{"cmd+shift+m":"move-other","shift+cmd+m":"ctrl+a"}"#.utf8).write(to:config)
 reject{_=try mappings()}
 print("PASS: two-way moves, exact bytes, Unicode, no overwrite, single pane, same pane, symlinks, folder/type and path guards, Movies, shortcut collisions, invalid keys, duplicate sources, replaced files and destinations.")
}
do {try tests()}catch{print(error);exit(1)}
'''
Path('checks.swift').write_text(s)
