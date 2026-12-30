import Cocoa
import Carbon

let fm = FileManager.default

let work=fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Glint Mac")
let config=work.appendingPathComponent("Glint-Keys.json")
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
 var path=raw.replacingOccurrences(of:"\\",with:"/")
 let home=fm.homeDirectoryForCurrentUser
 if path.hasPrefix("<drive>/"){path="Z:"+String(path.dropFirst(7))}
 if path.hasPrefix("<home>/"){path="C:/users/"+NSUserName()+String(path.dropFirst(6))}
 guard !path.split(separator:"/").contains("..") else {throw Issue("Đường dẫn không hợp lệ.")}
 if path.lowercased().hasPrefix("z:/"){return URL(fileURLWithPath:String(path.dropFirst(2))).standardizedFileURL}
 let profile="C:/users/"+NSUserName()+"/"
 if path.lowercased().hasPrefix(profile.lowercased()){
  let rest=String(path.dropFirst(profile.count))
  let parts=rest.split(separator:"/")
  if let top=parts.first,["Desktop","Documents","Downloads","Music","Pictures","Videos"].contains(String(top)){
   return home.appendingPathComponent(top=="Videos" ? "Movies":String(top)).appendingPathComponent(parts.dropFirst().joined(separator:"/")).standardizedFileURL
  }
 }
 throw Issue("Hãy mở thư mục Mac từ Quick access hoặc dùng ⌘⇧G.")

}
var livePanes:URL?
func activeSession()throws -> Saved.State.Session {
 if let livePanes {
  guard let data=try? Data(contentsOf:livePanes),
        let session=try? JSONDecoder().decode(Saved.State.Session.self,from:data) else {
   throw Issue("Glint chưa xác định được thư mục đang mở. Hãy chờ tải xong rồi thử lại.")
  }
  return session
 }
 return try JSONDecoder().decode(Saved.self,from:Data(contentsOf:stateFile)).state.session
}
func pair()throws-> [URL] {
 let s=try activeSession()
 guard s.dual,s.panes.count==2,(0...1).contains(s.activePane) else {throw Issue("Mở hai khung bằng ⌘⇧D trước.")}
 let p=try [s.panes[s.activePane].folder(),s.panes[1-s.activePane].folder()].map{$0.resolvingSymlinksInPath()}
 guard p[0].path != p[1].path else {throw Issue("Chọn hai thư mục khác nhau.")}
 return p
}
// Avoid starting another Wine process for each Ctrl shortcut. A missing
// permission or window title keeps the original, focus-checked Wine path.
weak var keyboardOwner:Process?
func deliverShortcut(_ spec:String)throws->Bool {
 guard spec.hasPrefix("ctrl+"), !spec.hasSuffix("+delete"),
       let owner=keyboardOwner,owner.isRunning,CGPreflightPostEventAccess() else {return false}
 let pid=owner.processIdentifier
 guard let windows=CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],0) as? [[String:Any]],
       let top=windows.first(where:{$0[kCGWindowOwnerPID as String] as? Int32 == pid && $0[kCGWindowLayer as String] as? Int == 0}),
       top[kCGWindowName as String] as? String == "Glint" else {return false}
 let (code,mods,_)=try shortcut(spec,mac:false)
 var flags:CGEventFlags=[.maskControl]
 if mods & UInt32(shiftKey) != 0 {flags.insert(.maskShift)}
 if mods & UInt32(optionKey) != 0 {flags.insert(.maskAlternate)}
 if functionKeys.contains(Int(code)) {flags.insert(.maskSecondaryFn)}
 guard let down=CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(code),keyDown:true),
       let up=CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(code),keyDown:false) else {return false}
 down.flags=flags
 up.flags=flags
 guard owner.isRunning,NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else {
  throw Issue("Glint đã mất tiêu điểm. Hãy chọn lại tệp rồi thử lại.")
 }
 // Never resend via the helper after posting, even if a response times out.
 down.postToPid(pid)
 usleep(16000)
 up.postToPid(pid)
 return true
}
func run(_ action:String)throws->[URL] {
 let proc=Process(), pipe=Pipe()
 proc.currentDirectoryURL=work
 proc.executableURL=URL(fileURLWithPath:"/bin/bash")
 proc.arguments=["start-original.sh","keys"]
 var env=ProcessInfo.processInfo.environment
 let ticket=UUID().uuidString
 let read=livePanes?.deletingLastPathComponent().appendingPathComponent("read-selection")
 if action=="move-other" {
  guard let read else {throw Issue("Chưa kết nối với Glint.")}
  try ticket.write(to:read,atomically:true,encoding:.utf8)
 }
 defer {if action=="move-other",let read {try? fm.removeItem(at:read)}}
 let spec=action=="move-other" ? "ctrl+shift+f10" : action
 if try !deliverShortcut(spec) {
  env["GLINT_SHORTCUT"]=try shortcut(spec,mac:false).2
  proc.environment=env
  proc.standardOutput=pipe
  try proc.run()
  _=pipe.fileHandleForReading.readDataToEndOfFile()
  proc.waitUntilExit()
  guard proc.terminationStatus==0 else { throw Issue("Glint đã mất tiêu điểm hoặc phím vẫn đang được giữ. Hãy chọn lại tệp rồi thử lại.") }
 }
 if action != "move-other" {return []}
 struct Selection: Decodable {let id:String; let paths:[String]}
 if let url=read?.deletingLastPathComponent().appendingPathComponent("selection.json") {
  for _ in 0..<100 {
   if let data=try? Data(contentsOf:url),let response=try? JSONDecoder().decode(Selection.self,from:data),response.id==ticket {
    try? fm.removeItem(at:url)
    guard !response.paths.isEmpty else {break}
    return try response.paths.map(local)
   }
   usleep(15000)
  }
 }
 throw Issue("Hãy chọn tệp trong khung danh sách.")
}
// Verify the same directory and the same regular files across the confirmation dialog.
struct FileIdentity:Equatable {
 let device:UInt64
 let inode:UInt64
 let date:Date?
 let size:UInt64?
 init(_ url:URL, directory:Bool = false)throws {
  let a=try fm.attributesOfItem(atPath:url.path)
  let type:FileAttributeType = directory ? .typeDirectory : .typeRegular
  guard a[.type] as? FileAttributeType == type,
        let volume=a[.systemNumber] as? NSNumber,let id=a[.systemFileNumber] as? NSNumber
   else {throw Issue("Tệp hoặc thư mục không hợp lệ. Hãy kiểm tra lại lựa chọn.")}
  device=volume.uint64Value
  inode=id.uint64Value
  date=directory ? nil : a[.modificationDate] as? Date
  size=directory ? nil : (a[.size] as? NSNumber)?.uint64Value
 }
}
struct Transfer {
 let destination:FileIdentity
 let sources:[FileIdentity]
 init(_ files:[URL],_ dest:URL)throws {
  destination=try FileIdentity(dest,directory:true)
  sources=try files.map{try FileIdentity($0)}
 }
 func confirm(_ files:[URL],_ dest:URL)throws {
  let current=try Transfer(files,dest)
  guard current.destination == destination, current.sources == sources else {
   throw Issue("Tệp nguồn hoặc thư mục đích đã thay đổi. Hãy chọn lại tệp.")
  }
 }
}
func validate(_ files:[URL],_ folders:[URL])throws {
 guard !files.isEmpty, folders.count==2 else {throw Issue("Hãy chọn tệp và mở đủ hai khung.")}
 guard Set(files.map(\.path)).count==files.count else {throw Issue("Danh sách có tệp bị trùng.")}
 let destination=folders[1]
 let dev=try fm.attributesOfItem(atPath:destination.path)[.systemNumber] as? NSNumber
 for f in files {
  let attrs=try fm.attributesOfItem(atPath:f.path)
  guard f.deletingLastPathComponent().resolvingSymlinksInPath().path==folders[0].path,attrs[.type] as? FileAttributeType == .typeRegular else {throw Issue("Chỉ chuyển được tệp thông thường trong thư mục đang mở.")}
  guard let dev,attrs[.systemNumber] as? NSNumber==dev else {throw Issue("Chỉ hỗ trợ di chuyển trên cùng một ổ đĩa.")}
  guard !fm.fileExists(atPath:destination.appendingPathComponent(f.lastPathComponent).path) else {throw Issue("Đã có tệp trùng tên — "+f.lastPathComponent)}
 }
}
func move(_ files:[URL],_ folders:[URL],confirm:Bool=true)throws {
 try validate(files,folders)
 let transfer=try Transfer(files,folders[1])
 if confirm {
  let prompt=NSAlert()
  prompt.messageText="Chuyển \(files.count) tệp đến \(folders[1].lastPathComponent)?"
  prompt.informativeText=folders[0].path+"\n→ "+folders[1].path+"\n\n"+files.prefix(8).map(\.lastPathComponent).joined(separator:"\n")+(files.count>8 ? "\n…":"")+"\n\nGlint không thể hoàn tác thao tác này."
  prompt.addButton(withTitle:"Chuyển")
  prompt.addButton(withTitle:"Hủy").keyEquivalent="\u{1b}"
  NSApp.activate(ignoringOtherApps:true)
  guard prompt.runModal() == .alertFirstButtonReturn else {return}
 }
 guard try pair().map(\.path)==folders.map(\.path) else {throw Issue("Khung thư mục đã đổi. Hãy thử lại.")}
 try validate(files,folders)
 try transfer.confirm(files,folders[1])
 for (i,f) in files.enumerated(){
  guard try FileIdentity(f)==transfer.sources[i],try FileIdentity(folders[1],directory:true)==transfer.destination else {throw Issue("Tệp hoặc đích đã đổi sau khi chuyển \(i) tệp.")}
  if renamex_np(f.path,folders[1].appendingPathComponent(f.lastPathComponent).path,UInt32(RENAME_EXCL)) != 0 {
   let reason=String(cString:strerror(errno))
   throw Issue("Đã chuyển \(i)/\(files.count) tệp. Dừng tại \(f.lastPathComponent) — "+reason)
  }
 }
}
// Physical ANSI codes are not in typing order (in particular, Y precedes T).
let macKeys:[String:Int]=[
 "a":kVK_ANSI_A,"b":kVK_ANSI_B,"c":kVK_ANSI_C,"d":kVK_ANSI_D,"e":kVK_ANSI_E,"f":kVK_ANSI_F,
 "g":kVK_ANSI_G,"h":kVK_ANSI_H,"i":kVK_ANSI_I,"j":kVK_ANSI_J,"k":kVK_ANSI_K,"l":kVK_ANSI_L,
 "m":kVK_ANSI_M,"n":kVK_ANSI_N,"o":kVK_ANSI_O,"p":kVK_ANSI_P,"q":kVK_ANSI_Q,"r":kVK_ANSI_R,
 "s":kVK_ANSI_S,"t":kVK_ANSI_T,"u":kVK_ANSI_U,"v":kVK_ANSI_V,"w":kVK_ANSI_W,"x":kVK_ANSI_X,
 "y":kVK_ANSI_Y,"z":kVK_ANSI_Z,
 "0":kVK_ANSI_0,"1":kVK_ANSI_1,"2":kVK_ANSI_2,"3":kVK_ANSI_3,"4":kVK_ANSI_4,"5":kVK_ANSI_5,
 "6":kVK_ANSI_6,"7":kVK_ANSI_7,"8":kVK_ANSI_8,"9":kVK_ANSI_9,
]
let functionKeys=[kVK_F1,kVK_F2,kVK_F3,kVK_F4,kVK_F5,kVK_F6,kVK_F7,kVK_F8,kVK_F9,kVK_F10,kVK_F11,kVK_F12]
func shortcut(_ spec:String,mac:Bool)throws->(UInt32,UInt32,String){
 var parts=spec.lowercased().split(separator:"+",omittingEmptySubsequences:false).map(String.init)
 guard let last=parts.popLast(),Set(parts).count==parts.count,parts.allSatisfy({["ctrl","cmd","alt","shift"].contains($0)}),mac || !parts.contains("cmd") else {throw Issue("Phím tắt không hợp lệ — "+spec)}
 var modifiers=0
 for (name,flag) in [("cmd",cmdKey),("ctrl",controlKey),("shift",shiftKey),("alt",optionKey)] where parts.contains(name){modifiers |= flag}
 let k:Int,vk:Int
 if last=="delete", !mac || parts.contains("cmd") {k=kVK_Delete;vk=46}
 else if last.first=="f",let n=Int(last.dropFirst()),(1...12).contains(n){k=functionKeys[n-1];vk=111+n}
 else if let n=macKeys[last],let v=last.uppercased().utf8.first,!mac || parts.contains("cmd") || parts.contains("ctrl") || parts.contains("alt"){k=n;vk=Int(v)}
 else {throw Issue("Phím tắt không hợp lệ — "+spec)}
 return (UInt32(k),UInt32(modifiers),["ctrl","shift","alt"].map{parts.contains($0) ? "1":"0"}.joined()+String(UnicodeScalar(vk)!))
}
func mappings()throws->[String:String]{
 let map=try JSONDecoder().decode([String:String].self,from:Data(contentsOf:config))
 var seen=Set<String>()
 for (key,value) in map {
  let (code,mods,_)=try shortcut(key,mac:true)
  guard seen.insert("\(code)-\(mods)").inserted else {throw Issue("Phím tắt bị trùng — "+key)}
  if !macCommands.contains(value) {_=try shortcut(value,mac:false)}
 }
 return map
}
let macCommands:Set<String> = ["close-window","move-other","copy-other","trash","cut-files","copy-files","paste-files","open-mac","reveal","folder-picker","show-folder","copy-path","go-home"]
func currentFolder()throws->URL {
 let s=try activeSession()
 guard s.panes.indices.contains(s.activePane) else {throw Issue("Chưa có thư mục đang mở.")}
 return try s.panes[s.activePane].folder().resolvingSymlinksInPath()
}
func navigate(_ folder:URL)throws{
 guard !folder.path.contains("\\") else {throw Issue("Tên thư mục chứa dấu gạch chéo ngược.")}
 let p=Process()
 p.currentDirectoryURL=work
 p.executableURL=URL(fileURLWithPath:"/bin/bash")
 p.arguments=["start-media-1.0.6.sh","open","Z:"+folder.path.replacingOccurrences(of:"/",with:"\\")]
 try p.run()
}
func windowRequest(_ action:String)throws{
 let p=Process()
 p.currentDirectoryURL=work
 p.executableURL=URL(fileURLWithPath:"/bin/bash")
 p.arguments=["start-original.sh","window",action]
 try p.run()
}
func needsMovePrompt(_ shortcut:String) -> Bool {
 shortcut.lowercased() != "cmd+m"
}
// Bind Cmd+M to the actual files and destination observed before dispatching Glint's undoable move.
final class MoveGuard {
 private let lock=NSLock()
 private var pending: (expires:TimeInterval, check:([URL],[URL])throws->Void)?
 func arm(_ files:[URL],_ folders:[URL]) throws {
  try validate(files,folders)
  let transfer=try Transfer(files,folders[1])
  guard try pair().map(\.path)==folders.map(\.path) else {throw Issue("Khung đã đổi.")}
  lock.lock();defer{lock.unlock()}
  let now=ProcessInfo.processInfo.systemUptime
  if let pending,pending.expires>now {throw Issue("Glint đang chờ chuyển tệp.")}
  pending=(now+10,{ sources,targets in
   guard try pair().map(\.path)==folders.map(\.path),
         files.map(\.path)==sources.map(\.path),
         targets.map(\.path)==files.map({folders[1].appendingPathComponent($0.lastPathComponent).path})
   else {throw Issue("Selection or pane changed. Nothing moved.")}
   try validate(files,folders)
   try transfer.confirm(files,folders[1])
  })
 }
 func cancel(){lock.lock();pending=nil;lock.unlock()}
 func verify(_ sources:[URL],_ targets:[URL]) throws {
  lock.lock()
  let item=pending
  pending=nil
  lock.unlock()
  if let item {
   guard item.expires>=ProcessInfo.processInfo.systemUptime else {throw Issue("Move expired. Please retry.")}
   try item.check(sources,targets)
  }
 }
}
let immediateMove=MoveGuard()
func execute(_ action:String,confirmMove:Bool=true)throws {
 switch action {
 case "close-window": try windowRequest("close")
 case "copy-other": _=try run("ctrl+shift+f8")
 case "trash": _=try run("delete")
 case "cut-files": _=try run("ctrl+x")
 case "move-other":
  let folders=try pair()
  let files=try run(action)
  if confirmMove {try move(files,folders)}
  else {
   try immediateMove.arm(files,folders)
   do {_=try run("ctrl+shift+f9")} catch {immediateMove.cancel();throw error}
  }
 case "show-folder":
  NSWorkspace.shared.open(try currentFolder())
 case "go-home": try navigate(fm.homeDirectoryForCurrentUser)
 case "folder-picker":
  let panel=NSOpenPanel()
  panel.canChooseDirectories=true
  panel.canChooseFiles=false
  panel.directoryURL=(try? currentFolder()) ?? fm.homeDirectoryForCurrentUser
  panel.prompt="Mở trong Glint"
  NSApp.activate(ignoringOtherApps:true)
  if panel.runModal() == .OK,let url=panel.url {try navigate(url)}
 case "paste-files": _=try run("ctrl+v")
 case "copy-files": _=try run("ctrl+c")
 case "open-mac","reveal","copy-path":
  let files=try run("move-other")
  switch action {
  case "copy-path":
   NSPasteboard.general.clearContents()
   NSPasteboard.general.setString(files.map(\.path).joined(separator:"\n"),forType:.string)
  case "reveal": NSWorkspace.shared.activateFileViewerSelecting(files)
  default:
   guard files.count==1,let f=files.first else {throw Issue("Chọn một tệp để mở.")}
   if (try f.resourceValues(forKeys:[.isDirectoryKey])).isDirectory == true {try navigate(f)}
   else if !NSWorkspace.shared.open(f){throw Issue("macOS không mở được tệp này.")}
  }
 default: _=try run(action)
 }
}
// Only correct the exact workspace offset measured by the Wine window on close.
// Do not infer positions for other screens, maximized windows or unrelated files.
func restoredFrame(_ saved:Data, _ snapshot:Data) -> Data? {
 guard snapshot.count==24,
       var object=try? JSONSerialization.jsonObject(with:saved) as? [String:Any],
       object["maximized"] as? Bool == false else { return nil }
 let rect=snapshot.withUnsafeBytes { bytes in
  (0..<6).map { Int(bytes.loadUnaligned(fromByteOffset:4*$0,as:Int32.self)) }
 }
 guard rect[0]<rect[2],rect[1]<rect[3],
       rect[4]>=0,rect[5]>=0,rect[4]+rect[5]>0 else {return nil}
 for (index,key) in ["left","top","right","bottom"].enumerated() {
  guard let value=object[key] as? Int,value==rect[index]-rect[4+index%2] else {return nil}
  object[key]=rect[index]
 }
 return try? JSONSerialization.data(withJSONObject:object)
}
func saveFrame(_ root:URL) {
 let file=work.appendingPathComponent("original/data/window.json")
 guard let measured=try? Data(contentsOf:root.appendingPathComponent("placement")),
       let saved=try? Data(contentsOf:file),
       let corrected=restoredFrame(saved,measured) else {return}
 try? corrected.write(to:file,options:.atomic)
}
let app=NSApplication.shared
app.setActivationPolicy(.accessory)
class Controller:NSObject, NSApplicationDelegate {
 func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{
  if wine?.isRunning==true{try? windowRequest("restore")}
  return true
 }
 @objc func closeWindow(){do{try windowRequest("close")}catch{alert(error)}}
 @objc func restore(){do{try windowRequest("restore")}catch{alert(error)}}
 var media:MediaService?
 var wine:Process?
 var status:NSStatusItem!
 var hotkeys=[EventHotKeyRef]()
 var activation: NSObjectProtocol?
 var registered=Set<String>()
 var retryAfter:TimeInterval=0
 var commands=[(String,Bool)]()
 var map=[String:String]()
 var busy=false
 var timer:Timer?
 func alert(_ error:Error){
  let a=NSAlert();a.messageText="Glint";a.informativeText=error.localizedDescription
  app.activate(ignoringOtherApps:true);a.runModal()
 }
 func clear(){for id in hotkeys {UnregisterEventHotKey(id)};hotkeys=[];commands=[];registered.removeAll();retryAfter=0}
 func active()->Bool {
  guard let front=NSWorkspace.shared.frontmostApplication,let wine,wine.isRunning else {return false}
  return front.processIdentifier==wine.processIdentifier
 }
 func sync(){
  if busy {return}
  guard active() else {
   if !registered.isEmpty || retryAfter != 0 {clear()}
   status.button?.title="Glint ⌘"
   status.button?.toolTip=nil
   return
  }
  // The previously active app may take a moment to release a shortcut.
  // Retry only missing keys without reassigning IDs of working shortcuts.
  let now=ProcessInfo.processInfo.systemUptime
  guard registered.count<map.count, now>=retryAfter else{return}
  retryAfter=now+0.5
  var unavailable=[String]()
  for (key,action) in map.sorted(by:{$0.key<$1.key}) where !registered.contains(key) {
   if let (code,mods,_)=try? shortcut(key,mac:true){
    var ref:EventHotKeyRef?
    let id=EventHotKeyID(signature:0x474c4e54,id:UInt32(commands.count))
    if RegisterEventHotKey(code,mods,id,GetApplicationEventTarget(),0,&ref)==noErr,let ref {
     registered.insert(key)
     hotkeys.append(ref)
     commands.append((action,needsMovePrompt(key)))
    } else {unavailable.append(key)}
   }
  }
  status.button?.title="Glint ⌘ · \(hotkeys.count)" + (unavailable.isEmpty ? "" : " ⚠")
  status.button?.toolTip=unavailable.isEmpty ? nil : "Không đăng ký được phím " + unavailable.joined(separator:", ")
 }
 @objc func choose(){do{try execute("folder-picker")}catch{alert(error)}}
 @objc func reveal(){do{try execute("show-folder")}catch{alert(error)}}
 @objc func home(){do{try execute("go-home")}catch{alert(error)}}
 @objc func reload(){do{map=try mappings();clear();sync()}catch{alert(error)}}
 @objc func edit(){NSWorkspace.shared.open([config],withApplicationAt:URL(fileURLWithPath:"/System/Applications/TextEdit.app"),configuration:NSWorkspace.OpenConfiguration())}
 @objc func quit(){clear();app.terminate(nil)}
 func press(_ i:Int){
  guard !busy,active(),commands.indices.contains(i) else {return}
  let (action,confirm)=commands[i];busy=true; clear()
  DispatchQueue.main.asyncAfter(deadline:.now()+0.12){[self] in
   defer{busy=false;sync()}
   guard active() else{return}
   do{try execute(action,confirmMove:confirm)}catch{alert(error)}
  }
 }
 func start(){
  status=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
  status.button?.title="Glint ⌘"
  let menu=NSMenu()
  for (name,fn) in [("Hiện Glint",#selector(restore)),("Mở thư mục Mac…   ⌘⇧G",#selector(choose)),("Thư mục cá nhân",#selector(home)),("Hiện thư mục trong Finder",#selector(reveal)),("Sửa phím tắt…",#selector(edit)),("Tải lại phím tắt",#selector(reload)),("Thoát Glint   ⌘Q",#selector(closeWindow))]{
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
  p.arguments=["start-media-1.0.6.sh","restore"]
  p.terminationHandler={proc in DispatchQueue.main.async{
   if let media=controller.media {
    if proc.terminationStatus==0 {saveFrame(media.root)}
    media.stop()
   }
   app.terminate(nil)
  }}
  wine=p
  do {
   let service = try MediaService()
   service.verifyMove = immediateMove.verify
   media = service
   livePanes = service.root.appendingPathComponent("panes.json")
   service.attach(p)
   p.environment?["GLINT_MAC_VERSION"]=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String
   let close=map.keys.sorted().first {map[$0]=="ctrl+w"}
   let symbols=["cmd":"⌘","ctrl":"⌃","shift":"⇧","alt":"⌥"]
   p.environment?["GLINT_MAC_CLOSE_TAB"]=close?.lowercased().split(separator:"+").map {
    symbols[String($0)] ?? String($0).uppercased()
   }.joined()
   try p.run()
   keyboardOwner=p
   service.preview.returnPID = p.processIdentifier
  } catch {media?.stop();alert(error);quit()}
  // Rebind immediately on focus changes, retaining the timer for Wine window transitions.
  activation=NSWorkspace.shared.notificationCenter.addObserver(
   forName:NSWorkspace.didActivateApplicationNotification,object:nil,queue:.main
  ){[weak self] _ in self?.sync()}
  timer=Timer.scheduledTimer(withTimeInterval:0.12,repeats:true){[weak self]_ in self?.sync()}
 }
}
let controller=Controller()
app.delegate=controller
controller.start()
app.run()
