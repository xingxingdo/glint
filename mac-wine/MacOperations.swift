import Cocoa
import Darwin

// One writer per session. Clipboard work is serialized on the application thread.
final class MacOperations {
    typealias Object = [String:Any]
    private let writer = DispatchQueue(label:"glint.mac.files", qos:.userInitiated)
    private let clipboard: NSPasteboard
    var verifyMove: (([URL],[URL])throws->Void)?
    let drag = MacDrag()
    private var cut: Int?
    init(clipboard: NSPasteboard = .general) { self.clipboard = clipboard }

    func process(_ file: URL, complete: @escaping (Data)->Void) {
        do {
            let data = try Data(contentsOf:file)
            guard data.count <= 32*1024*1024, let body = try JSONSerialization.jsonObject(with:data) as? Object,
                  let op = body["op"] as? String else {throw Issue("Invalid Mac request")}
            if op == "drag" {
                guard let paths = body["paths"] as? [String], !paths.isEmpty,
                      let main = body["main"] as? Bool else {throw Issue("Invalid drag request")}
                let urls = try paths.map { raw -> URL in
                    let url = try path(raw)
                    guard fm.fileExists(atPath:url.path) else {throw Issue("Không tìm thấy " + url.lastPathComponent)}
                    return url
                }
                let created = try file.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate
                DispatchQueue.main.async {
                    let age = created.map { Date().timeIntervalSince($0) } ?? .infinity
                    let sincePress = CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.leftMouseDown)
                    guard age < 1, age <= sincePress + 0.01 else {
                        complete(Data(#"{"value":null}"#.utf8)); return
                    }
                    self.drag.start(urls,main:main) { position in
                        complete((try? JSONEncoder().encode(["value":position])) ?? Data())
                    }
                }
                return
            }
            let queue = op.hasPrefix("clip-") ? DispatchQueue.main : writer
            queue.async {
                do {
                    let value = try self.handle(op,body)
                    complete(try JSONSerialization.data(withJSONObject:["value":value]))
                } catch {complete(Self.error(error))}
            }
        } catch {complete(Self.error(error))}
    }

    private static func error(_ error: Error) -> Data {
        (try? JSONSerialization.data(withJSONObject:["error":error.localizedDescription])) ?? Data()
    }

    private func path(_ input: String) throws -> URL {
        let raw = input.hasPrefix("\\\\?\\") ? String(input.dropFirst(4)) : input
        guard !raw.utf8.contains(0), !raw.contains(":\\\\"), !raw.dropFirst(2).contains(":"),
              !raw.split(separator:"\\").contains(".") else {throw Issue("Invalid Mac path")}
        return try local(raw)
    }

    func handle(_ op: String, _ body: Object) throws -> Any {
        let invalid = Issue("Invalid Mac operation")
        switch op {
        case "clip-set":
            guard let paths = body["paths"] as? [String], !paths.isEmpty else {throw invalid}
            let urls = try paths.map(path)
            for url in urls { _ = try Identity(url) }
            clipboard.clearContents()
            guard clipboard.writeObjects(urls.map{$0 as NSURL}) else {throw Issue("Cannot copy files to the clipboard")}
            cut = body["cut"] as? Bool == true ? clipboard.changeCount : nil
            return true
        case "clip-get":
            let urls = clipboard.readObjects(forClasses:[NSURL.self], options:[.urlReadingFileURLsOnly:true]) as? [URL] ?? []
            guard !urls.contains(where:{$0.path.contains("\\") || $0.path.contains(":")}) else {
                throw Issue("Unsupported character in file name")
            }
            return ["paths":urls.map(winePath),"cut":cut == clipboard.changeCount] as Object
        case "clip-clear":
            if cut == clipboard.changeCount {clipboard.clearContents()}
            cut = nil
            return true
        case "marks-read","marks-write":
            guard let labels = body["labels"] as? [Object] else {throw invalid}
            let palette = Palette(labels)
            if op == "marks-read" {
                guard let paths = body["paths"] as? [String] else {throw invalid}
                return paths.map { raw -> Any in
                    do {return try palette.read(path(raw)) ?? NSNull() as Any}
                    catch {return error.localizedDescription}
                }
            }
            guard let items = body["items"] as? [Object] else {throw invalid}
            return items.map { item -> Any in
                do {
                    guard let raw = item["path"] as? String, let before = item["before"] as? Object,
                          let after = item["after"] as? Object else {throw invalid}
                    try palette.write(path(raw),before,after)
                    return NSNull()
                } catch {return error.localizedDescription}
            }
        case "copy","move","rename","restore","trash":
            guard let pairs = body["pairs"] as? [[String]], !pairs.isEmpty else {throw invalid}
            if op == "move",let verifyMove {
                guard pairs.allSatisfy({$0.count==2}) else {throw invalid}
                try verifyMove(pairs.map{try path($0[0])},pairs.map{try path($0[1])})
            }
            var plan = [Step](), sources = Set<String>(), targets = Set<String>()
            for pair in pairs {
                guard pair.count == 2 else {throw invalid}
                let src = try path(pair[0])
                let source = try Identity(src)
                let from = canonical(src)
                guard sources.insert(from).inserted, src.pathComponents.count > 2,
                      from != fm.homeDirectoryForCurrentUser.path,
                      ![".Trash",".Trashes"].contains(src.lastPathComponent) else {throw Issue("Protected or duplicate source: "+src.lastPathComponent)}
                if op == "trash" {
                    guard !src.pathComponents.contains(".Trash"), !src.pathComponents.contains(".Trashes") else {throw invalid}
                    plan.append(Step(src,source,nil,nil))
                    continue
                }
                var to = try path(pair[1])
                let parent = to.deletingLastPathComponent()
                let dest = try Identity(parent)
                guard dest.directory else {throw invalid}
                if op == "copy", canonical(to) == from {
                    to = try duplicate(to,targets)
                }
                let target = canonical(to)
                // On case-insensitive APFS, File.txt and file.txt can be the same
                // directory entry. Keep the exclusive rename even for that case.
                let caseChange = op == "rename" && target != from &&
                    target.lowercased() == from.lowercased() &&
                    (try? Identity(to)) == source &&
                    (try? parent.resourceValues(forKeys:[.volumeSupportsCaseSensitiveNamesKey])
                        .volumeSupportsCaseSensitiveNames) == false
                guard targets.insert(target.lowercased()).inserted, caseChange || !exists(to), target != from,
                      !target.hasPrefix(from+"/") else {throw Issue("Destination already exists or is inside the source: "+to.lastPathComponent)}
                guard op == "copy" || source.device == dest.device else {throw Issue("Across volumes, copy first and verify the copy.")}
                if op == "rename", parent.resolvingSymlinksInPath().path != src.deletingLastPathComponent().resolvingSymlinksInPath().path {throw invalid}
                plan.append(Step(src,source,to,dest))
            }
            // A selected parent cannot be moved out from underneath another source or destination.
            for item in plan {
                for url in [item.src,item.to].compactMap({$0}) {
                    var parent = url.deletingLastPathComponent().resolvingSymlinksInPath()
                    while parent.path != "/" {
                        guard !sources.contains(parent.path) else {throw Issue("Nested selection or destination")}
                        parent.deleteLastPathComponent()
                    }
                }
            }
            var done = [String]()
            for item in plan {
                do {done.append(winePath(try item.perform(op)))}
                catch {throw Issue("\(done.count)/\(plan.count) completed. \(item.src.lastPathComponent) — "+error.localizedDescription)}
            }
            return done
        default: throw invalid
        }
    }

    private func canonical(_ url:URL) -> String {
        url.deletingLastPathComponent().resolvingSymlinksInPath().appendingPathComponent(url.lastPathComponent).path
    }
    private func exists(_ url:URL) -> Bool {
        var st = stat()
        return lstat(url.path,&st) == 0 || errno != ENOENT
    }
    private func duplicate(_ original:URL,_ pending:Set<String>) throws -> URL {
        let ext = original.pathExtension
        let stem = original.deletingPathExtension().lastPathComponent
        for number in 1...10000 {
            let suffix = (number == 1 ? " copy":" copy \(number)") + (ext.isEmpty ? "":"."+ext)
            let url = original.deletingLastPathComponent().appendingPathComponent(stem+suffix)
            if !exists(url), !pending.contains(canonical(url).lowercased()) {return url}
        }
        throw Issue("No available copy name")
    }
    private struct Identity: Equatable {
        let device: dev_t
        let inode: ino_t
        let directory: Bool
        let changed: String
        init(_ url:URL) throws {
            var st = stat()
            guard lstat(url.path,&st) == 0 else {throw Issue(String(cString:strerror(errno)))}
            device = st.st_dev
            inode = st.st_ino
            directory = st.st_mode & S_IFMT == S_IFDIR
            changed = directory ? "" : "\(st.st_mtimespec.tv_sec)-\(st.st_mtimespec.tv_nsec)-\(st.st_size)"
            guard directory || st.st_mode & S_IFMT == S_IFREG || st.st_mode & S_IFMT == S_IFLNK else {throw Issue("Unsupported file type")}
        }
    }
    private struct Step {
        let src:URL, source:Identity, to:URL?, dest:Identity?
        init(_ src:URL,_ source:Identity,_ to:URL?,_ dest:Identity?) {
            self.src=src; self.source=source; self.to=to; self.dest=dest
        }
        func perform(_ op:String) throws -> URL {
            let changed = Issue("The source or destination has changed")
            guard try Identity(src) == source else {throw changed}
            guard let to, let dest else {
                var result:NSURL?
                try fm.trashItem(at:src,resultingItemURL:&result)
                guard let result else {throw Issue("In Trash. Use Finder to restore.")}
                return result as URL
            }
            let parent = to.deletingLastPathComponent()
            guard try Identity(parent) == dest else {throw changed}
            func commit(_ file:URL) throws {
                guard try Identity(parent) == dest, try Identity(src) == source else {throw changed}
                guard renamex_np(file.path,to.path,UInt32(RENAME_EXCL)) == 0 else {throw Issue(String(cString:strerror(errno)))}
            }
            if op == "copy" {
                let stage = parent.appendingPathComponent(".glint-"+UUID().uuidString)
                try fm.createDirectory(at:stage,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
                defer {try? fm.removeItem(at:stage)}
                let item = stage.appendingPathComponent("item")
                try fm.copyItem(at:src,to:item)
                try commit(item)
            } else {try commit(src)}
            return to
        }
    }
}

// Finder stores an ordered array of names with optional newline + palette number.
// Keep all unrelated Finder tags and keep Glint's text marks separate.
private struct Palette {
    typealias Object = MacOperations.Object
    private let finder = "com.apple.metadata:_kMDItemUserTags"
    private let extra = "io.github.xingxingdo.glint.marks"
    private let codes = [6,7,5,2,4,3,1]
    private let names:[String]
    init(_ labels:[Object]) { names = labels.compactMap{$0["name"] as? String} }

    private func get(_ url:URL,_ name:String) throws -> Data? {
        let count = getxattr(url.path,name,nil,0,0,XATTR_NOFOLLOW)
        if count == -1 && (errno == ENOATTR || errno == ENOTSUP) {return nil}
        guard count >= 0, count <= 1024*1024 else {throw Issue("Cannot read "+name)}
        var data = Data(count:count)
        let size = data.withUnsafeMutableBytes {getxattr(url.path,name,$0.baseAddress,count,0,XATTR_NOFOLLOW)}
        guard size == count else {throw Issue("Metadata changed. Try again.")}
        return data
    }
    private func set(_ url:URL,_ name:String,_ value:Data?) throws {
        if let value {
            let result = value.withUnsafeBytes {setxattr(url.path,name,$0.baseAddress,value.count,0,XATTR_NOFOLLOW)}
            guard result == 0 else {throw Issue(String(cString:strerror(errno)))}
        } else if removexattr(url.path,name,XATTR_NOFOLLOW) != 0 && errno != ENOATTR {
            throw Issue(String(cString:strerror(errno)))
        }
    }
    private func list(_ data:Data?) throws -> [String] {
        guard let data else {return []}
        guard let tags = try PropertyListSerialization.propertyList(from:data,format:nil) as? [String] else {throw Issue("Unknown Finder tag format")}
        return tags
    }
    private func code(_ token:String) -> Int? {
        guard let suffix = token.split(separator:"\n",omittingEmptySubsequences:false).last,
              token.contains("\n"), let n = Int(suffix), codes.contains(n) else {return nil}
        return n
    }
    private func label(_ token:String) -> String? {
        guard let n = code(token),let i = codes.firstIndex(of:n),names.indices.contains(i) else {return nil}
        return names[i]
    }
    private func metadata(_ data:Data?) throws -> Object {
        guard let data else {return [:]}
        guard let result = try JSONSerialization.jsonObject(with:data) as? Object else {throw Issue("Unknown Glint tag format")}
        return result
    }
    func read(_ url:URL) throws -> Object? {
        let tags = try list(get(url,finder))
        let saved = try get(url,extra)
        let meta = try metadata(saved)
        var result:Object = ["tags":meta["tags"] as? [String] ?? [],"comment":meta["comment"] ?? NSNull()]
        if let token = meta["token"] as? String, tags.contains(token) {
            result["label"] = meta["label"] ?? label(token)
        } else if let value = tags.compactMap(label).first {
            result["label"] = value
        } else if saved == nil {return nil}
        return result
    }
    func write(_ url:URL,_ before:Object,_ after:Object) throws {
        let old = try get(url,finder), previous = try get(url,extra)
        var tags = try list(old)
        let meta = try metadata(previous)
        let oldName = before["label"] as? String, newName = after["label"] as? String
        let owned = meta["token"] as? String
        var record = after
        if let owned {record["token"] = owned}
        if oldName != newName {
            // Only remove the managed entry or the exact selected standard Finder tag.
            if let owned, let i = tags.firstIndex(of:owned) {tags.remove(at:i)}
            else if let oldName, let i = tags.firstIndex(where:{label($0)==oldName && $0.hasPrefix(oldName+"\n")}) {
                tags.remove(at:i)
            }
            record["token"] = nil
            if let newName {
                guard let index = names.firstIndex(of:newName), !newName.contains("\n") else {throw Issue("Invalid label")}
                let token = newName+"\n"+String(index < codes.count ? codes[index]:0)
                tags.removeAll{$0==token}
                tags.insert(token,at:0)
                record["token"] = token
            }
        }
        let data = try JSONSerialization.data(withJSONObject:record,options:[.sortedKeys])
        let changed = try list(old) != tags
        let updated = tags.isEmpty ? nil : try PropertyListSerialization.data(fromPropertyList:tags,format:.binary,options:0)
        guard try get(url,finder)==old, try get(url,extra)==previous else {throw Issue("Tags changed. Try again.")}
        if changed {try set(url,finder,updated)}
        do {try set(url,extra,data)}
        catch {
            if changed, try get(url,finder)==updated {try set(url,finder,old)}
            throw error
        }
    }
}
