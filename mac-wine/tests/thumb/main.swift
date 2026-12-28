import Cocoa
let fm = FileManager.default
let work = URL(fileURLWithPath:fm.currentDirectoryPath)
struct Issue:Error {init(_ s:String){}}
func local(_ s:String)throws->URL {
    guard s.hasPrefix("Z:") else {throw Issue("")}
    return URL(fileURLWithPath:String(s.dropFirst(2)).replacingOccurrences(of:"\\",with:"/"))
}
let app = NSApplication.shared
let service = try MediaService()
let folder = work.appendingPathComponent("Matrix")
let files = try fm.contentsOfDirectory(atPath:folder.path).sorted()
let start = Date()
let sizes = [48,180,384]
let repeats = Int(ProcessInfo.processInfo.environment["GLINT_REPEATS"] ?? "2") ?? 2
var failed = [String]()
for r in 0..<repeats {
 for (i,name) in files.enumerated() {
  for (j,size) in sizes.enumerated() {
   let path = "Z:"+folder.appendingPathComponent(name).path.replacingOccurrences(of:"/",with:"\\")
   let req:[String:Any] = ["kind":"thumb","path":path,"size":size]
   try JSONSerialization.data(withJSONObject:req).write(to:service.root.appendingPathComponent("in/1-\(r*10000+i*10+j)"),options:.atomic)
  }
 }
}
var hashes = [String:Data]()
for r in 0..<repeats {
 for (i,name) in files.enumerated() {
  for (j,size) in sizes.enumerated() {
   let path = service.root.appendingPathComponent("1-\(r*10000+i*10+j)")
   while !fm.fileExists(atPath:path.path) && Date().timeIntervalSince(start)<25 {RunLoop.current.run(until:Date().addingTimeInterval(0.01))}
   guard let data = try? Data(contentsOf:path),data.count>8 else {failed.append("missing "+name);continue}
   let w = data.withUnsafeBytes { Int($0.loadUnaligned(as:UInt32.self)) }
   let h = data.withUnsafeBytes { Int($0.loadUnaligned(fromByteOffset:4,as:UInt32.self)) }
   let key = String(size)+name
   if r==0 && j==1 {print(name,w,h,data.count)}
   if w*h*4+8 != data.count || max(w,h)>size || !data.dropFirst(8).contains(where:{$0 != 0}) { failed.append(key) }
   if ["Landscape.png","Photo.HEIC","Test.webp","Test.tiff","Archive.zip","Large.zip","Paths.zip","Đoạn phim 01.mp4"].contains(name) && abs(Double(w)/Double(h)-16.0/9)>0.05 {failed.append(key+" landscape")}
   if ["Ảnh dọc.jpg","Portrait.mov","Old.avi","Demo.mkv","Nested.zip","Graphic.gif"].contains(name) && abs(Double(w)/Double(h)-2.0/3)>0.05 {failed.append(key+" portrait")}
   try fm.removeItem(at:path)
   if let old = hashes[key],old != data {failed.append(key+" changed")}
   hashes[key]=data
  }
 }
}
for size in sizes {
 let k=String(size)
 if hashes[k+"Archive.zip"]==hashes[k+"Landscape.png"] || hashes[k+"Empty.zip"]==hashes[k+"Documents.zip"] { failed.append("ZIP badge or count") }
}
// Exercise a complete file request over the same directory watcher as thumbnails.
let source = folder.appendingPathComponent("Landscape.png")
let destination = work.appendingPathComponent("Copy Đồ án.png")
let job = ["op":"copy","pairs":[[winePath(source),winePath(destination)]]] as [String:Any]
let contents = try JSONSerialization.data(withJSONObject:job)
for id in ["op-2-10","op-2-11"] {
    let reply = service.root.appendingPathComponent(id)
    try contents.write(to:service.root.appendingPathComponent("in/"+id),options:.atomic)
    let limit=Date().addingTimeInterval(5)
    while !fm.fileExists(atPath:reply.path), Date() < limit {RunLoop.current.run(until:Date().addingTimeInterval(0.01))}
    let data = try Data(contentsOf:reply)
    let decoded = try JSONSerialization.jsonObject(with:data) as! [String:Any]
    if id=="op-2-10" {
        if decoded["value"] as? [String] != [winePath(destination)] {failed.append("copy receipt")}
    } else if decoded["error"] == nil {failed.append("collision")}
    if try Data(contentsOf:source) != Data(contentsOf:destination) {failed.append("file bytes")}
}
service.stop()
print(files.count * repeats * sizes.count,"requests",Date().timeIntervalSince(start),"s",failed)
exit(failed.isEmpty ? 0 : 1)
