import Cocoa
import Carbon

let fm = FileManager.default

let work=URL(fileURLWithPath:Bundle.main.object(forInfoDictionaryKey:"GlintWork") as! String)
let out=work.deletingLastPathComponent().appendingPathComponent("outputs")
let config = out.appendingPathComponent("Glint-Keys.json")
let stateFile = work.appendingPathComponent("original/data/state.json")

struct Issue: LocalizedError {
 let message:String
 init(_ message:String){self.message=message}
 var errorDescription:String?{message}
}
struct Pane:Decodable {
 let active:Int
 let paths:[String]
 func folder()throws->URL {
  guard paths.indices.contains(active) else {throw Issue("No active folder")}
  return try local(paths[active])
 }
}
struct Saved:Decodable {
 struct State:Decodable {
  struct Session:Decodable {let dual:Bool;let activePane:Int;let panes:[Pane]}
  let session:Session
 }
 let state:State
}
func local(_ raw:String)throws->URL {
 let path=raw.replacingOccurrences(of:"<drive>",with:"Z:").replacingOccurrences(of:"\\",with:"/")
 guard path.lowercased().hasPrefix("z:/"),!path.contains("/../") else {throw Issue("Use ordinary Mac folders under Z: in both panes.")}
 return URL(fileURLWithPath:String(path.dropFirst(2))).standardizedFileURL
}
func pair()throws-> [URL] {
 let s=try JSONDecoder().decode(Saved.self,from:Data(contentsOf:stateFile)).state.session
 guard s.dual,s.panes.count==2,(0...1).contains(s.activePane) else {throw Issue("Open two panes first with Ctrl+Shift+D.")}
 let p=try [s.panes[s.activePane].folder(),s.panes[1-s.activePane].folder()].map{$0.resolvingSymlinksInPath()}
 guard p[0].path != p[1].path else {throw Issue("Choose two different folders.")}
 return p
}
func run(_ action:String)throws->[URL] {
 let proc=Process(), pipe=Pipe()
 proc.currentDirectoryURL=work
 proc.executableURL=URL(fileURLWithPath:"/bin/bash")
 proc.arguments=["start-original.sh","keys"]
 var env=ProcessInfo.processInfo.environment
 env["GLINT_SHORTCUT"]=action=="move-other" ? "" : try shortcut(action,mac:false).2
 proc.environment=env
 proc.standardOutput=pipe
 try proc.run()
 let bytes=pipe.fileHandleForReading.readDataToEndOfFile()
 proc.waitUntilExit()
 guard proc.terminationStatus==0 else { throw Issue("Focus the file list, select files and release the shortcut. No files were moved.") }
 if action != "move-other" {return []}
 guard let text=String(data:bytes,encoding:.utf8) else {throw Issue("Invalid selection")}
 let lines=text.split(whereSeparator:{$0.isNewline}).map(String.init)
 guard let first=lines.first,let total=Int(first.split(separator:" ").last ?? ""),total>0,total==lines.count-1 else {throw Issue("Select one or more files first.")}
 return try lines.dropFirst().map(local)
}
func validate(_ files:[URL],_ folders:[URL])throws {
 guard !files.isEmpty else {throw Issue("No files selected.")}
 let destination=folders[1]
 let dev=try fm.attributesOfItem(atPath:destination.path)[.systemNumber] as? NSNumber
 for f in files {
  let attrs=try fm.attributesOfItem(atPath:f.path)
  guard f.deletingLastPathComponent().resolvingSymlinksInPath().path==folders[0].path,attrs[.type] as? FileAttributeType == .typeRegular else {throw Issue("Only regular files in the active pane can be moved.")}
  guard let dev,attrs[.systemNumber] as? NSNumber==dev else {throw Issue("Cross-volume moves are unavailable.")}
  guard !fm.fileExists(atPath:destination.appendingPathComponent(f.lastPathComponent).path) else {throw Issue("Name already exists — "+f.lastPathComponent)}
 }
}
func move(_ files:[URL],_ folders:[URL])throws {
 try validate(files,folders)
 let attrs=try files.map{try fm.attributesOfItem(atPath:$0.path)[.systemFileNumber] as? NSNumber}
 let prompt=NSAlert()
  prompt.messageText="Move \(files.count) file(s) to \(folders[1].lastPathComponent)?"
  prompt.informativeText=folders[0].path+"\n→ "+folders[1].path+"\n\n"+files.prefix(8).map(\.lastPathComponent).joined(separator:"\n")+(files.count>8 ? "\n…":"")+"\n\nThis move uses macOS and is outside Glint’s undo history."
  prompt.addButton(withTitle:"Move")
  prompt.addButton(withTitle:"Cancel").keyEquivalent="\u{1b}"
  NSApp.activate(ignoringOtherApps:true)
  guard prompt.runModal() == .alertFirstButtonReturn else {return}
 guard try pair().map(\.path)==folders.map(\.path) else {throw Issue("The panes changed. Please try again.")}
 try validate(files,folders)
 for (i,f) in files.enumerated(){
  guard let before=attrs[i],try fm.attributesOfItem(atPath:f.path)[.systemFileNumber] as? NSNumber==before else {throw Issue("Selection changed after \(i) moves.")}
  if renamex_np(f.path,folders[1].appendingPathComponent(f.lastPathComponent).path,UInt32(RENAME_EXCL)) != 0 {
   let reason=String(cString:strerror(errno))
   throw Issue("Moved \(i) of \(files.count). Stopped at \(f.lastPathComponent) — "+reason)
  }
 }
}
let letters=Array("asdfhgzxcv bqwerty123465=97-80]ou[ip lj'k;\\,/nm. ")
let functionKeys=[122,120,99,118,96,97,98,100,101,109,103,111]
func shortcut(_ spec:String,mac:Bool)throws->(UInt32,UInt32,String){
 var parts=spec.lowercased().split(separator:"+").map(String.init)
 guard let last=parts.popLast(),Set(parts).count==parts.count,parts.allSatisfy({["ctrl","cmd","alt","shift"].contains($0)}),mac || !parts.contains("cmd") else {throw Issue("Invalid shortcut "+spec)}
 var modifiers=0
 for (name,flag) in [("cmd",cmdKey),("ctrl",controlKey),("shift",shiftKey),("alt",optionKey)] where parts.contains(name){modifiers |= flag}
 let k:Int,vk:Int
 if last.first=="f",let n=Int(last.dropFirst()),(1...12).contains(n){k=functionKeys[n-1];vk=111+n}
 else if last.count==1,let c=last.first,c.isASCII,(c.isLetter || c.isNumber),let n=letters.firstIndex(of:c),let v=last.uppercased().utf8.first,!mac || parts.contains("cmd") || parts.contains("ctrl") || parts.contains("alt"){k=n;vk=Int(v)}
 else {throw Issue("Invalid shortcut "+spec)}
 return (UInt32(k),UInt32(modifiers),["ctrl","shift","alt"].map{parts.contains($0) ? "1":"0"}.joined()+String(UnicodeScalar(vk)!))
}
func mappings()throws->[String:String]{
 let map=try JSONDecoder().decode([String:String].self,from:Data(contentsOf:config))
 var seen=Set<String>()
 for (key,value) in map {
  let (code,mods,_)=try shortcut(key,mac:true)
  guard seen.insert("\(code)-\(mods)").inserted else {throw Issue("Duplicate shortcut "+key)}
  if value != "move-other" {_=try shortcut(value,mac:false)}
 }
 return map
}
func execute(_ action:String)throws {
 if action=="move-other" {
  let folders=try pair()
  let files=try run(action)
  try move(files,folders)
 } else {_=try run(action)}
}
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
class Controller:NSObject {
 var wine:Process?
 var status:NSStatusItem!
 var hotkeys=[EventHotKeyRef]()
 var commands=[String]()
 var map=[String:String]()
 var busy=false
 var timer:Timer?
 func alert(_ error:Error){
  let a=NSAlert();a.messageText="Glint";a.informativeText=error.localizedDescription
  app.activate(ignoringOtherApps:true);a.runModal()
 }
 func clear(){for id in hotkeys {UnregisterEventHotKey(id)};hotkeys=[];commands=[]}
 func active()->Bool {
  guard let front=NSWorkspace.shared.frontmostApplication,let wine,wine.isRunning else {return false}
  return front.processIdentifier==wine.processIdentifier
 }
 func sync(){
  if busy {return}
  guard active() else {if !hotkeys.isEmpty {clear();status.button?.title="Glint ⌘"};return}
  if !hotkeys.isEmpty{return}
  for (key,action) in map.sorted(by:{$0.key<$1.key}) {
   if let (code,mods,_)=try? shortcut(key,mac:true){
    var ref:EventHotKeyRef?
    let id=EventHotKeyID(signature:0x474c4e54,id:UInt32(commands.count))
    if RegisterEventHotKey(code,mods,id,GetApplicationEventTarget(),0,&ref)==noErr,let ref {hotkeys.append(ref);commands.append(action)}
   }
  }
  status.button?.title="Glint ⌘ · \(hotkeys.count)"
 }
 @objc func reload(){do{map=try mappings();clear();sync()}catch{alert(error)}}
 @objc func edit(){NSWorkspace.shared.open([config],withApplicationAt:URL(fileURLWithPath:"/System/Applications/TextEdit.app"),configuration:NSWorkspace.OpenConfiguration())}
 @objc func quit(){clear();app.terminate(nil)}
 func press(_ i:Int){
  guard !busy,active(),commands.indices.contains(i) else {return}
  let action=commands[i];busy=true; clear()
  DispatchQueue.main.asyncAfter(deadline:.now()+0.12){[self] in
   defer{busy=false;sync()}
   guard active() else{return}
   do{try execute(action)}catch{alert(error)}
  }
 }
 func start(){
  status=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
  status.button?.title="Glint ⌘"
  let menu=NSMenu()
  for (name,fn) in [("Edit shortcuts…",#selector(edit)),("Reload shortcuts",#selector(reload)),("Quit shortcut helper",#selector(quit))]{
   let item=NSMenuItem(title:name,action:fn,keyEquivalent:"");item.target=self;menu.addItem(item)
  }
  status.menu=menu
  reload()
  var event=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
  InstallEventHandler(GetApplicationEventTarget(),{_,e,ptr in
   var id=EventHotKeyID()
   guard let e,let ptr,GetEventParameter(e,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id)==noErr,id.signature==0x474c4e54 else{return OSStatus(eventNotHandledErr)}
   Unmanaged<Controller>.fromOpaque(ptr).takeUnretainedValue().press(Int(id.id))
   return noErr
  },1,&event,Unmanaged.passUnretained(self).toOpaque(),nil)
  let p=Process()
  p.executableURL=URL(fileURLWithPath:"/bin/bash")
  p.currentDirectoryURL=work
  let home="Z:"+fm.homeDirectoryForCurrentUser.path.replacingOccurrences(of:"/",with:"\\")
  p.arguments=["start-original.sh","open",CommandLine.arguments.contains("--test-window") ? "Z:"+work.appendingPathComponent("MoveTest/Left").path.replacingOccurrences(of:"/",with:"\\") : home]
  p.terminationHandler={_ in DispatchQueue.main.async{app.terminate(nil)}}
  wine=p
  do{try p.run()}catch{alert(error);quit()}
  timer=Timer.scheduledTimer(withTimeInterval:0.12,repeats:true){[weak self]_ in self?.sync()}
 }
}
let controller=Controller()
controller.start()
app.run()
