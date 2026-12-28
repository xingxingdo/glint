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
 guard proc.terminationStatus==0 else { throw Issue("Hãy chọn tệp trong Glint rồi nhả phím tắt. Chưa chuyển tệp nào.") }
 if action != "move-other" {return []}
 guard let text=String(data:bytes,encoding:.utf8) else {throw Issue("Invalid selection")}
 let lines=text.split(whereSeparator:{$0.isNewline}).map(String.init)
 guard let first=lines.first,let total=Int(first.split(separator:" ").last ?? ""),total>0,total==lines.count-1 else {throw Issue("Hãy chọn ít nhất một tệp.")}
 return try lines.dropFirst().map(local)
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
let letters=Array("asdfhgzxcv bqwerty123465=97-80]ou[ip lj'k;\\,/nm. ")
let functionKeys=[122,120,99,118,96,97,98,100,101,109,103,111]
func shortcut(_ spec:String,mac:Bool)throws->(UInt32,UInt32,String){
 var parts=spec.lowercased().split(separator:"+",omittingEmptySubsequences:false).map(String.init)
 guard let last=parts.popLast(),Set(parts).count==parts.count,parts.allSatisfy({["ctrl","cmd","alt","shift"].contains($0)}),mac || !parts.contains("cmd") else {throw Issue("Phím tắt không hợp lệ — "+spec)}
 var modifiers=0
 for (name,flag) in [("cmd",cmdKey),("ctrl",controlKey),("shift",shiftKey),("alt",optionKey)] where parts.contains(name){modifiers |= flag}
 let k:Int,vk:Int
 if last.first=="f",let n=Int(last.dropFirst()),(1...12).contains(n){k=functionKeys[n-1];vk=111+n}
 else if last.count==1,let c=last.first,c.isASCII,(c.isLetter || c.isNumber),let n=letters.firstIndex(of:c),let v=last.uppercased().utf8.first,!mac || parts.contains("cmd") || parts.contains("ctrl") || parts.contains("alt"){k=n;vk=Int(v)}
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
let macCommands:Set<String> = ["close-window","move-other","copy-files","paste-files","open-mac","reveal","folder-picker","show-folder","copy-path","go-home"]
func currentFolder()throws->URL {
 let s=try activeSession()
 guard s.panes.indices.contains(s.activePane) else {throw Issue("Chưa có thư mục đang mở.")}
 return try s.panes[s.activePane].folder().resolvingSymlinksInPath()
}
func paste() throws {
 let clipboard=NSPasteboard.general
 let files=clipboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL] ?? []
 if files.isEmpty {
   if clipboard.string(forType:.string) != nil {_=try run("ctrl+v");return}
   throw Issue("Hãy dùng ⌘C để sao chép tệp từ Finder hoặc Glint trước.")
 }
 let dest=try currentFolder()
 var names=Set<String>()
 for f in files {
  let attrs=try fm.attributesOfItem(atPath:f.path)
  guard attrs[.type] as? FileAttributeType == .typeRegular else {throw Issue("Chức năng dán trên Mac hiện chỉ hỗ trợ tệp thông thường.")}
  guard names.insert(f.lastPathComponent.lowercased()).inserted,!fm.fileExists(atPath:dest.appendingPathComponent(f.lastPathComponent).path) else {throw Issue("Trùng tên, chưa sao chép tệp nào. "+f.lastPathComponent)}
 }
 let transfer=try Transfer(files,dest)
 let alert=NSAlert()
 alert.messageText="Sao chép \(files.count) tệp vào \(dest.lastPathComponent)?"
 alert.informativeText=dest.path+"\n\n"+files.prefix(10).map(\.lastPathComponent).joined(separator:"\n")
 alert.addButton(withTitle:"Sao chép")
 alert.addButton(withTitle:"Hủy").keyEquivalent="\u{1b}"
 NSApp.activate(ignoringOtherApps:true)
 guard alert.runModal() == .alertFirstButtonReturn else {return}
 guard try currentFolder().path==dest.path else {throw Issue("Thư mục đã thay đổi. Hãy thử lại.")}
 try transfer.confirm(files,dest)
 for f in files where fm.fileExists(atPath:dest.appendingPathComponent(f.lastPathComponent).path) {
  throw Issue("Đã xuất hiện tệp trùng tên. Chưa sao chép tệp nào. "+f.lastPathComponent)
 }
 for (n,f) in files.enumerated(){
  do {
   guard try FileIdentity(f)==transfer.sources[n],try FileIdentity(dest,directory:true)==transfer.destination else {throw Issue("Tệp hoặc đích đã thay đổi.")}
   try fm.copyItem(at:f,to:dest.appendingPathComponent(f.lastPathComponent))
  }
  catch {throw Issue("Đã sao chép \(n)/\(files.count) tệp. "+error.localizedDescription)}
 }
}
func navigate(_ folder:URL)throws{
 guard !folder.path.contains("\\") else {throw Issue("Tên thư mục chứa dấu gạch chéo ngược.")}
 let p=Process()
 p.currentDirectoryURL=work
 p.executableURL=URL(fileURLWithPath:"/bin/bash")
 p.arguments=["start-media.sh","open","Z:"+folder.path.replacingOccurrences(of:"/",with:"\\")]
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
func execute(_ action:String,confirmMove:Bool=true)throws {
 switch action {
 case "close-window": try windowRequest("close")
 case "move-other":
  let folders=try pair()
  let files=try run(action)
  try move(files,folders,confirm:confirmMove)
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
 case "paste-files": try paste()
 case "copy-files","open-mac","reveal","copy-path":
  let files=try run("move-other")
  switch action {
  case "copy-files":
   NSPasteboard.general.clearContents()
   guard NSPasteboard.general.writeObjects(files.map{$0 as NSURL}) else {throw Issue("Không thể sao chép tệp vào clipboard.")}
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
 var commands=[(String,Bool)]()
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
    if RegisterEventHotKey(code,mods,id,GetApplicationEventTarget(),0,&ref)==noErr,let ref {hotkeys.append(ref);commands.append((action,needsMovePrompt(key)))}
   }
  }
  status.button?.title="Glint ⌘ · \(hotkeys.count)"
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
  p.arguments=["start-media.sh","restore"]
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
   media = service
   livePanes = service.root.appendingPathComponent("panes.json")
   service.attach(p)
   let close=map.keys.sorted().first {map[$0]=="ctrl+w"}
   let symbols=["cmd":"⌘","ctrl":"⌃","shift":"⇧","alt":"⌥"]
   p.environment?["GLINT_MAC_CLOSE_TAB"]=close?.lowercased().split(separator:"+").map {
    symbols[String($0)] ?? String($0).uppercased()
   }.joined()
   try p.run()
   service.preview.returnPID = p.processIdentifier
  } catch {media?.stop();alert(error);quit()}
  timer=Timer.scheduledTimer(withTimeInterval:0.12,repeats:true){[weak self]_ in self?.sync()}
 }
}
let controller=Controller()
app.delegate=controller
controller.start()
app.run()
