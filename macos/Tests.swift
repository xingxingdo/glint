import Foundation
@main struct Tests {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sub = root.appendingPathComponent("Ảnh")
        try fm.createDirectory(at:sub,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:root) }
        try Data([1,2,3]).write(to:sub.appendingPathComponent("Tết.TXT"))
        try Data([4,5]).write(to:root.appendingPathComponent(".hidden"))
        try Data([6]).write(to:root.appendingPathComponent("a.txt"))
        try fm.createSymbolicLink(at:sub.appendingPathComponent("loop"),withDestinationURL:root)
        let visible = try Disk.list(root,"",false).0
        precondition(visible.count == 2 && visible.first?.folder == true)
        let all = try Disk.list(root,"",true).0
        precondition(all.count == 3)
        let matches = try Disk.list(root,"tết.txt",false).0
        precondition(matches.count == 1 && matches[0].bytes == 3)
        let total = try Disk.size(root)
        precondition(total == 6)
        let links = try Disk.list(root,"loop",true).0
        precondition(links.count == 1 && !links[0].folder)
        do { _ = try Disk.list(root.appendingPathComponent("missing"),"",true); fatalError() } catch {}
        print("6 checks passed")
    }
}
