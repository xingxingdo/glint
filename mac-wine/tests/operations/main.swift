import Cocoa
let fm = FileManager.default
struct Issue: LocalizedError {
    let text:String
    init(_ text:String){self.text=text}
    var errorDescription:String?{text}
}
let work=fm.temporaryDirectory.appendingPathComponent("glint-qa-"+UUID().uuidString)
func local(_ raw:String)throws->URL {
    guard raw.hasPrefix("Z:"),!raw.contains("..") else {throw Issue("Path")}
    let url=URL(fileURLWithPath:String(raw.dropFirst(2)).replacingOccurrences(of:"\\",with:"/"))
    guard url.path.hasPrefix(work.path+"/") || (url.pathComponents.contains(".Trash") && url.lastPathComponent.contains(work.lastPathComponent)) else {throw Issue("Outside fixtures: "+url.path)}
    return url
}
func winePath(_ u:URL)->String {"Z:"+u.path.replacingOccurrences(of:"/",with:"\\")}
let pb=NSPasteboard.withUniqueName()
let ops=MacOperations(clipboard:pb)
typealias Object = MacOperations.Object
func check(_ test:@autoclosure () throws -> Bool,_ line:Int = #line) throws {
    if try !test(){throw Issue("Failed line \(line)")}
}
func reject(_ test:() throws -> Void,_ line:Int = #line) throws {
    do {try test()} catch {return}
    throw Issue("Expected rejection at \(line)")
}
func perform(_ op:String,_ pairs:[[URL]]) throws -> [String] {
    try ops.handle(op,["pairs":pairs.map{$0.map(winePath)}]) as! [String]
}
func run() throws {
    let a=work.appendingPathComponent("left"), b=work.appendingPathComponent("right")
    try fm.createDirectory(at:a,withIntermediateDirectories:true)
    defer {try? fm.removeItem(at:work);pb.releaseGlobally()}
    try fm.createDirectory(at:b,withIntermediateDirectories:true)
    let f=a.appendingPathComponent("Đồ án 你好 "+work.lastPathComponent+".txt"),g=b.appendingPathComponent(f.lastPathComponent)
    let sub=a.appendingPathComponent("Folder"),sub2=b.appendingPathComponent("Folder")
    try fm.createDirectory(at:sub,withIntermediateDirectories:false)
    let data=Data([1,255,50,10])
    try data.write(to:f)
    try data.write(to:sub.appendingPathComponent("nested"))
    let paths=[f,sub].map(winePath)
    // Drive the same async request handler used by Wine. Never start a
    // real drag while the tests are running alongside an active desktop.
    let request = work.appendingPathComponent("drag-request")
    func dragReply(_ inputs:[String]) throws -> Object {
        try JSONSerialization.data(withJSONObject:["op":"drag","paths":inputs,"main":true]).write(to:request)
        try fm.setAttributes([.modificationDate:Date(timeIntervalSinceNow:-5)],ofItemAtPath:request.path)
        var answer:Data?
        ops.process(request) {answer=$0}
        let end=Date(timeIntervalSinceNow:2)
        while answer == nil && Date()<end {
            RunLoop.main.run(until:Date(timeIntervalSinceNow:0.01))
        }
        return try JSONSerialization.jsonObject(with:answer ?? Data()) as! Object
    }
    let mixed=a.appendingPathComponent("Report.TXT"), lower=a.appendingPathComponent("report.txt")
    try data.write(to:mixed)
    _=try perform("rename",[[mixed,lower]])
    try check(try fm.contentsOfDirectory(atPath:a.path).contains("report.txt"))
    _=try perform("rename",[[lower,mixed]])
    try check(try fm.contentsOfDirectory(atPath:a.path).contains("Report.TXT"))
    try reject { _=try perform("rename",[[f,mixed]]) }
    try check(try Data(contentsOf:mixed)==data && Data(contentsOf:f)==data)
    print("PASS rename case and undo, no replacement of existing files")
    let sequence = pb.changeCount
    try check(try dragReply(paths)["value"] is NSNull)
    try check(try dragReply([])["error"] is String)
    try check(try dragReply([paths[0],"Z:\\..\\blocked"])["error"] is String)
    try check(try dragReply(paths+[winePath(g)])["error"] is String)
    try check(pb.changeCount == sequence)
    print("PASS stale, empty, invalid and missing drag inputs, clipboard unchanged")
    for cut in [true,false] {
        _=try ops.handle("clip-set",["paths":paths,"cut":cut])
        let row=try ops.handle("clip-get",[:]) as! Object
        try check(row["paths"] as? [String] == paths && row["cut"] as? Bool == cut)
        _=try ops.handle("clip-clear",[:])
        try check((pb.pasteboardItems?.count ?? 0) == (cut ? 0:2))
    }
    _=try ops.handle("clip-set",["paths":paths,"cut":true])
    pb.clearContents()
    pb.setString("new",forType:.string)
    _=try ops.handle("clip-clear",[:])
    try check(pb.string(forType:.string) == "new")
    print("PASS clipboard, cut state, external change")
    try reject {_=try perform("copy",[[sub,sub.appendingPathComponent("nested-dir")]])}
    try reject {_=try perform("move",[[f,g],[f,g]])}
    try reject {_=try perform("purge",[[f,g]])}
    try reject {_=try perform("move",[[f,g],[sub,sub]])}
    try check(fm.fileExists(atPath:f.path) && !fm.fileExists(atPath:g.path))
    let first=try perform("copy",[[f,f]]), second=try perform("copy",[[f,f]])
    try check(first != second && Data(contentsOf:local(first[0])) == data)
    let link=b.appendingPathComponent("dangling")
    try fm.createSymbolicLink(at:link,withDestinationURL:b.appendingPathComponent("missing"))
    try reject {_=try perform("copy",[[f,link]])}
    print("PASS recursion, duplicate sources, permanent delete refused, atomic preflight, duplicate names, broken link")
    let extra="com.apple.metadata:_kMDItemUserTags"
    let other="Client project\n4"
    let old=try PropertyListSerialization.data(fromPropertyList:[other,"Keep me"],format:.binary,options:0)
    try check(old.withUnsafeBytes{setxattr(f.path,extra,$0.baseAddress,old.count,0,0)}==0)
    let labels=["Red","Orange","Yellow","Green","Blue","Purple","Gray"].map{["name":$0]}
    func marks(_ p:[String])throws->[Object] {
        let result=try ops.handle("marks-read",["paths":p,"labels":labels]) as! [Any]
        return result.map{$0 as? Object ?? [:]}
    }
    let codes=[6,7,5,2,4,3,1]
    try check(try marks(paths)[0]["label"] as? String == "Blue")
    for i in [0,1,2,3,4,5,6,-1,0] {
        let before=try marks(paths)
        let name:String? = i<0 ? nil : labels[i]["name"]
        let after:Object=["label":name as Any,"tags":["Family"],"comment":"Tiếng Việt"]
        let items:[Object]=paths.enumerated().map{["path":$0.element,"before":before[$0.offset],"after":after]}
        let result=try ops.handle("marks-write",["items":items,"labels":labels]) as! [Any]
        try check(result.allSatisfy{$0 is NSNull})
        let rows=try marks(paths)
        try check(rows[1]["label"] as? String == name)
        try check(rows.allSatisfy{$0["tags"] as? [String] == ["Family"] && $0["comment"] as? String == "Tiếng Việt"})
        var buffer=Data(count:4096)
        let n=buffer.withUnsafeMutableBytes{getxattr(f.path,extra,$0.baseAddress,4096,0,0)}
        try check(n>0)
        let tokens=try PropertyListSerialization.propertyList(from:buffer.prefix(n),format:nil) as! [String]
        if i == 0 {
            let checkURL = NSURL(fileURLWithPath:f.path)
            var found: AnyObject?
            try checkURL.getResourceValue(&found,forKey:.tagNamesKey)
            try check((found as? [String])?.contains("Red") == true)
            print("PASS macOS reports Red via NSURL.tagNamesKey")
        }
        let expected=[other,"Keep me"]
        try check(tokens == (i<0 ? expected : [name!+"\n"+String(codes[i])]+expected))
    }
    print("PASS seven Finder colors, folder + file, clear, custom tags and text preserved")
    _=try perform("copy",[[f,g],[sub,sub2]])
    try check(try Data(contentsOf:g)==data && Data(contentsOf:sub2.appendingPathComponent("nested"))==data)
    try check(try marks([winePath(g)])[0]["label"] as? String == "Red")
    try reject {_=try perform("move",[[f,g]])}
    let renamed=b.appendingPathComponent("renamed.txt")
    _=try perform("rename",[[g,renamed]])
    _=try perform("move",[[renamed,g]])
    try check(try Data(contentsOf:g)==data)
    print("PASS folder copy, byte equality, tags copied, rename and move")
    if ProcessInfo.processInfo.environment["GLINT_TEST_TRASH"]=="1" {
        let receipt=try perform("trash",[[g,g]])
        print("Trash receipt",receipt[0])
        try check(!fm.fileExists(atPath:g.path))
        _=try perform("restore",[[local(receipt[0]),g]])
        try check(try Data(contentsOf:g)==data && marks([winePath(g)])[0]["label"] as? String == "Red")
        print("PASS macOS Trash, restore, bytes and tags")
    }
}
do {try run()}catch{print("FAIL",error);exit(1)}
