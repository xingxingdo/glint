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
defer {service.stop()}
func pump(_ delay:Double) {RunLoop.current.run(until:Date().addingTimeInterval(delay))}
let volumes = try JSONSerialization.jsonObject(with:Data(contentsOf:service.root.appendingPathComponent("volumes.json"))) as! [[Any]]
let paths = volumes.compactMap {$0.first as? String}
precondition(paths.first == "Z:\\" && paths.count == Set(paths).count && paths.allSatisfy {$0.hasPrefix("Z:\\")})
print("macOS volumes",volumes.count,volumes.map {$0[2]})
let extra = try JSONSerialization.jsonObject(with:Data(contentsOf:service.root.appendingPathComponent("places.json"))) as! [[String]]
precondition(extra.contains {$0[1]=="Z:\\Applications"})
print("extra places",extra.count)
var passed = true
for (idx,name) in ["Đoạn phim 01.mp4","Portrait.mov","Demo.mkv","Old.avi","Rotated.mp4","Silent.m4a","Bad.mp4"].enumerated() {
    let dir = service.root.appendingPathComponent("player-1-\(idx)")
    try fm.createDirectory(at:dir,withIntermediateDirectories:false)
    defer {try? fm.removeItem(at:dir);pump(0.12)}
    let audio = name == "Silent.m4a"
    let rotated = name == "Rotated.mp4"
    let path = "Z:"+work.appendingPathComponent((audio || rotated ? "PanelFixtures/" : "Matrix/")+name).path
    try Data(path.utf8).write(to:dir.appendingPathComponent(audio ? "audio":"video"))
    func command(_ value:String) throws {
        try Data(value.utf8).write(to:dir.appendingPathComponent("command"),options:.atomic)
    }
    try command("0 0.2 1 1 0 0 320")
    let packet = dir.appendingPathComponent("packet")
    let start = Date()
    var progress = 0, frames = Set<Data>()
    var status = "timeout"
    while Date().timeIntervalSince(start) < 9 {
        pump(0.02)
        guard let data = try? Data(contentsOf:packet) else {continue}
        try fm.removeItem(at:packet)
        if data == Data("error".utf8) {status = "error";break}
        guard let line = data.firstIndex(of:10) else {continue}
        let header = String(decoding:data[..<line],as:UTF8.self).split(separator:" ").compactMap {Double($0)}
        precondition(header.count==7)
        let jpeg = data.suffix(from:line+1)
        if !jpeg.isEmpty {
            let image = NSBitmapImageRep(data:jpeg)!
            precondition(image.pixelsWide<=321 && image.pixelsHigh<=321)
            if rotated {precondition(image.pixelsHigh > image.pixelsWide)}
            frames.insert(jpeg)
        }
        if rotated || audio {precondition(header[3]==1)}
        if progress==0 && header[5]==0 && (audio || !frames.isEmpty) {
            try command("1 0.2 1 1 0 0 320")
            progress = 1
        } else if progress==1 && header[4]>0.3 && header[5]==1 && (audio || frames.count>=3) {
            try command("0 0.5 0 1 1 1.5 320")
            progress = 2
        } else if progress==2 && abs(header[4]-1.5)<0.15 && header[5]==0 {
            try command("1 0.5 1 2 1 1.5 320")
            progress = 3
        } else if progress==3 && header[6]==1 {
            status="ended";break
        }
    }
    print(name,progress,frames.count,status)
    if status != (name=="Bad.mp4" ? "error":"ended") {passed=false}
}
if !passed { throw Issue("Panel") }
