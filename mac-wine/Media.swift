import Cocoa
import ImageIO
import AVKit
import CoreText

private let images: Set<String> = ["jpg","jpeg","jpe","png","heic","heif","gif","tif","tiff","webp","bmp","avif","ico","dng","cr2","cr3","nef","arw","psd","jxl","jp2","raf","orf","rw2"]
private let movies: Set<String> = ["mp4","mov","m4v","avi","mkv","webm","wmv","mpeg","mpg","ts","mts","m2ts","flv","3gp","ogv","vob","mxf"]
private let formats = "mov,matroska,webm,avi,mpeg,mpegts,asf,flv,ogg,mxf,hevc,h264"
private func tool(_ name: String) -> URL? {
    ["/opt/homebrew/bin/","/usr/local/bin/","/opt/homebrew/opt/ffmpeg/bin/"].map {
        URL(fileURLWithPath: $0 + name)
    }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
}

private func decode(_ source: CGImageSource?, _ edge: Int) -> CGImage? {
    guard let source,
          let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString:Any],
          let w = p[kCGImagePropertyPixelWidth] as? Double,
          let h = p[kCGImagePropertyPixelHeight] as? Double,
          w > 0, h > 0, w*h <= 150_000_000 else { return nil }
    let options: [CFString:Any] = [
        kCGImageSourceCreateThumbnailFromImageAlways:true,
        kCGImageSourceCreateThumbnailWithTransform:true,
        kCGImageSourceShouldCacheImmediately:true,
        kCGImageSourceThumbnailMaxPixelSize:max(128,edge)
    ]
    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
}

// Inspect regular payloads in memory only. No archive paths are written to disk.
private func archiveCover(_ url: URL, _ edge: Int) -> (CGImage?,String) {
    let locale = zip_locale()
    let previous = uselocale(locale)
    defer {
        if let locale {
            uselocale(previous)
            freelocale(locale)
        }
    }
    guard let reader = archive_read_new() else { return (nil,"?") }
    defer { archive_read_free(reader) }
    archive_read_support_format_zip(reader)
    archive_read_set_options(reader, "zip:!mac-ext")
    guard archive_read_open_filename(reader, url.path, 65536) == 0 else { return (nil,"?") }
    var count = 0, budget = 16 * 1024 * 1024, attempts = 0
    var entry: OpaquePointer?
    for _ in 0..<4096 {
        let rc = archive_read_next_header(reader, &entry)
        if rc == 1 { return (nil, String(count)) }
        guard rc >= -20, let entry else { return (nil,"?") }
        guard let path = archive_entry_pathname_utf8(entry) ?? archive_entry_pathname(entry) else { continue }
        let name = String(cString:path)
        if name.hasSuffix("/") || name.hasPrefix("__MACOSX/") || name.split(separator:"/").last?.hasPrefix(".") == true { continue }
        count += 1
        let size = Int(archive_entry_size(entry))
        guard attempts < 6, size > 0, size <= budget, images.contains((name as NSString).pathExtension.lowercased()) else { continue }
        attempts += 1
        budget -= size
        var bytes = Data(count:size)
        let n = bytes.withUnsafeMutableBytes { archive_read_data(reader, $0.baseAddress, size) }
        if n == size, let image = decode(CGImageSourceCreateWithData(bytes as CFData, nil),edge) {
            return (image,"")
        }
    }
    return (nil,"…")
}

private func videoFrame(_ url: URL, _ edge: Int) -> CGImage? {
    guard let executable = tool("ffmpeg") else {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url:url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width:edge,height:edge)
        return try? generator.copyCGImage(at:.zero,actualTime:nil)
    }
    let process = Process(), pipe = Pipe()
    process.executableURL = executable
    process.arguments = ["-nostdin","-loglevel","error","-protocol_whitelist","file","-format_whitelist",formats,
                         "-threads","2","-i",url.path,"-an","-sn","-frames:v","1","-vf",
                         "scale=\(edge):\(edge):force_original_aspect_ratio=decrease","-c:v","png","-f","image2pipe","pipe:1"]
    process.standardOutput = pipe
    process.standardError = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    DispatchQueue.global().asyncAfter(deadline:.now()+6) {
        if process.isRunning { kill(process.processIdentifier,SIGKILL) }
    }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return decode(CGImageSourceCreateWithData(data as CFData,nil),edge)
}

private func label(_ text:String, _ ctx:CGContext, _ box:CGRect) {
    ctx.setFillColor(CGColor(srgbRed:0.08,green:0.2,blue:0.35,alpha:0.97))
    ctx.addPath(CGPath(roundedRect:box,cornerWidth:box.height*0.18,cornerHeight:box.height*0.18,transform:nil))
    ctx.fillPath()
    let font = CTFontCreateWithName("Helvetica-Bold" as CFString,min(box.height*0.66,box.width/CGFloat(text.count)),nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[
        .font:font,.foregroundColor:CGColor(gray:1,alpha:1)]))
    ctx.textPosition = CGPoint(x:box.midX-CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil))/2,y:box.midY-CTFontGetCapHeight(font)/2)
    CTLineDraw(line,ctx)
}

func thumbnail(_ url:URL, edge:Int) -> Data {
    let ext = url.pathExtension.lowercased()
    var image:CGImage?, info:String?
    if images.contains(ext) {
        image = decode(CGImageSourceCreateWithURL(url as CFURL,nil),edge)
    } else if movies.contains(ext) {
        image = videoFrame(url,edge)
    } else if ext == "zip" || ext == "cbz" {
        (image,info) = archiveCover(url,edge)
    }
    if image == nil && info == nil {
        image = NSWorkspace.shared.icon(forFile:url.path).cgImage(forProposedRect:nil,context:nil,hints:nil)
    }
    let w = image?.width ?? edge, h = image?.height ?? edge
    let scale = min(1,Double(edge)/Double(max(w,h)))
    let width = max(1,Int(Double(w)*scale)), height = max(1,Int(Double(h)*scale))
    var pixels = Data(count:width*height*4)
    let success = pixels.withUnsafeMutableBytes { (ptr:UnsafeMutableRawBufferPointer) -> Bool in
        guard let ctx = CGContext(data:ptr.baseAddress,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {return false}
        let rect = CGRect(x:0,y:0,width:width,height:height)
        if let image {ctx.draw(image,in:rect)}
        if let info {
            let s = min(rect.height,rect.width)
            if image == nil {
                ctx.setFillColor(CGColor(srgbRed:0.98,green:0.76,blue:0.32,alpha:1))
                ctx.addPath(CGPath(roundedRect:rect.insetBy(dx:s*0.13,dy:s*0.04),cornerWidth:s*0.08,cornerHeight:s*0.08,transform:nil))
                ctx.fillPath()
                label("ZIP",ctx,CGRect(x:s*0.21,y:s*0.46,width:s*0.58,height:s*0.28))
                label(info,ctx,CGRect(x:s*0.29,y:s*0.18,width:s*0.42,height:s*0.20))
            } else {
                label("ZIP",ctx,CGRect(x:s*0.025,y:s*0.025,width:s*0.49,height:s*0.24))
            }
        }
        return true
    }
    guard success else {return Data()}
    var reply = [UInt32(width).littleEndian,UInt32(height).littleEndian].withUnsafeBytes {Data($0)}
    reply.append(pixels)
    return reply
}

private final class MovieWindow: NSWindow {
    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown && [49,53].contains(event.keyCode) {
            if !event.isARepeat { performClose(nil) }
            return
        }
        super.sendEvent(event)
    }
}

final class MoviePreview: NSObject, NSWindowDelegate {
    private var window: MovieWindow?
    private var player: AVPlayer?
    private var itemObserver: NSKeyValueObservation?
    private var fallback: Process?
    var returnPID: pid_t?
    private var generation = 0
    func stop() {
        generation += 1
        itemObserver = nil
        player?.pause()
        player?.replaceCurrentItem(with:nil)
        player = nil
        window?.delegate = nil
        window?.close()
        window = nil
        if let p = fallback, p.isRunning { p.terminate() }
        fallback = nil
    }
    private func restore() {
        if let returnPID { NSRunningApplication(processIdentifier:returnPID)?.activate(options:[]) }
    }
    func windowWillClose(_ notification: Notification) {
        window = nil
        stop()
        restore()
    }
    func play(_ url:URL) {
        stop()
        let token = generation
        guard ["mp4","mov","m4v","3gp"].contains(url.pathExtension.lowercased()) || tool("ffplay") == nil else {
            playOther(url)
            return
        }
        let frame = NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1100,height:700)
        let width = min(900,frame.width*0.78)
        let w = MovieWindow(contentRect:NSRect(x:0,y:0,width:width,height:min(frame.height*0.8,width*0.625)),
                     styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
        window = w
        w.title = url.lastPathComponent
        w.isReleasedWhenClosed = false
        w.delegate = self
        let view = AVPlayerView()
        view.controlsStyle = .floating
        let item = AVPlayerItem(url:url)
        let av = AVPlayer(playerItem:item)
        player = av
        view.player = av
        w.contentView = view
        w.center()
        #if GLINT_BACKGROUND_CHECK
        w.ignoresMouseEvents = true
        w.alphaValue = 0
        w.orderBack(nil)
        #else
        NSApp.activate(ignoringOtherApps:true)
        w.makeKeyAndOrderFront(nil)
        #endif
        itemObserver = item.observe(\.status,options:[.initial,.new]) { [weak self] item,_ in
            DispatchQueue.main.async {
                guard let self, self.generation == token else { return }
                if item.status == .failed {
                    self.stop()
                    self.playOther(url)
                }
            }
        }
        av.play()
        DispatchQueue.main.asyncAfter(deadline:.now()+7) { [weak self] in
            guard let self, self.generation == token, item.status == .unknown || item.presentationSize == .zero else {return}
            self.stop()
            self.playOther(url)
        }
    }
    private func playOther(_ url:URL) {
        guard let exe = tool("ffplay") else { failure(url); return }
        let p = Process()
        p.executableURL = exe
        p.arguments = ["-loglevel","error","-protocol_whitelist","file","-format_whitelist",formats,
            "-window_title","Glint · "+url.lastPathComponent,"-autoexit","-i",url.path]
        #if GLINT_BACKGROUND_CHECK
        p.arguments?.insert(contentsOf:["-left","-4000","-top","-4000"],at:0)
        #endif
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        p.standardError = errors
        let token = generation
        fallback = p
        do {try p.run()} catch {fallback = nil; failure(url); return}
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            // ffplay can return 0 after demuxer errors. Drain stderr without retaining media paths.
            var reported = false
            while true {
                let bytes = errors.fileHandleForReading.availableData
                if bytes.isEmpty {break}
                if bytes.count > 8 {reported = true}
            }
            p.waitUntilExit()
            let failed = reported || p.terminationStatus != 0
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == token else {return}
                self.fallback = nil
                if failed {self.failure(url)}
                else {self.restore()}
            }
        }
    }
    private func failure(_ url:URL) {
        let alert = NSAlert()
        alert.messageText = "Không thể phát " + url.lastPathComponent
        alert.informativeText = tool("ffplay") == nil ? "Định dạng này cần ffplay trong FFmpeg cho macOS." : "Tệp có thể bị hỏng hoặc định dạng chưa được hỗ trợ."
        NSApp.activate(ignoringOtherApps:true)
        alert.runModal()
        restore()
    }
}

private struct Request: Decodable {
    let kind:String
    let path:String
    let size:Int
}

final class MediaService {
    let root:URL
    private let inbox:URL
    private let jobs = OperationQueue()
    private let reader = DispatchQueue(label:"glint.media.inbox",qos:.userInitiated)
    private var source:DispatchSourceFileSystemObject?
    private var retry:DispatchSourceTimer?
    let preview = MoviePreview()
    private let volumes = DispatchQueue(label:"glint.volumes",qos:.utility)
    private var observers = [NSObjectProtocol]()
    private var sessions = [String:PanelPlayer]()
    private var scan:Timer?
    private var playback:Timer?
    private func discover() {
        let ids = (try? fm.contentsOfDirectory(atPath:root.path)) ?? []
        for id in ids where id.hasPrefix("player-") && sessions[id] == nil {
            let dir = root.appendingPathComponent(id)
            for type in ["video","audio"] {
                guard let path = try? String(contentsOf:dir.appendingPathComponent(type),encoding:.utf8) else {continue}
                let url = resolve(path)
                sessions[id] = PanelPlayer(dir,url,type == "video")
                break
            }
        }
        if !sessions.isEmpty && playback == nil {
            let t = Timer(timeInterval:1/24,repeats:true) { [weak self] _ in
                guard let self else {return}
                for (id, player) in self.sessions where !player.tick() {
                    player.stop()
                    self.sessions.removeValue(forKey:id)
                }
                if self.sessions.isEmpty {self.playback?.invalidate(); self.playback = nil}
            }
            playback = t
            RunLoop.main.add(t,forMode:.common)
        }
    }
    init() throws {
        root = fm.temporaryDirectory.appendingPathComponent("Glint-"+UUID().uuidString,isDirectory:true)
        inbox = root.appendingPathComponent("in",isDirectory:true)
        jobs.maxConcurrentOperationCount = 4
        jobs.qualityOfService = .userInitiated
        try fm.createDirectory(at:root,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        try fm.createDirectory(at:inbox,withIntermediateDirectories:false)
        let fd = open(inbox.path,O_EVTONLY)
        guard fd >= 0 else { throw Issue("Không theo dõi được thư mục xem trước.") }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:.write,queue:reader)
        self.source = source
        source.setEventHandler { [weak self] in self?.drain() }
        source.setCancelHandler {close(fd)}
        source.resume()
        // Coalesced directory notifications can race an atomic rename, particularly under Wine.
        let timer = DispatchSource.makeTimerSource(queue:reader)
        timer.schedule(deadline:.now()+0.25,repeating:0.25,leeway:.milliseconds(40))
        timer.setEventHandler { [weak self] in self?.drain() }
        retry = timer
        timer.resume()
        writePlaces(root)
        writeVolumes(root)
        for event in [NSWorkspace.didMountNotification,NSWorkspace.didUnmountNotification,NSWorkspace.didRenameVolumeNotification] {
            let handle = NSWorkspace.shared.notificationCenter.addObserver(forName:event,object:nil,queue:.main) { [weak self] _ in
                guard let self else {return}; let dir = self.root; self.volumes.async { writeVolumes(dir) }
            }
            observers.append(handle)
        }
        let t = Timer(timeInterval:0.18,repeats:true) { [weak self] _ in self?.discover() }
        scan = t
        RunLoop.main.add(t,forMode:.common)
    }
    func attach(_ p:Process) {
        operations.drag.owner = p
        var env = ProcessInfo.processInfo.environment
        env["GLINT_MAC_MEDIA"] = "Z:"+root.path.replacingOccurrences(of:"/",with:"\\")
        env["GLINT_MAC_HOME"] = winePath(fm.homeDirectoryForCurrentUser)
        p.environment = env
    }
    func stop() {
        scan?.invalidate()
        playback?.invalidate()
        for observer in observers {NSWorkspace.shared.notificationCenter.removeObserver(observer)}
        for player in sessions.values {player.stop()}
        sessions.removeAll()
        source?.cancel()
        retry?.cancel()
        jobs.cancelAllOperations()
        preview.stop()
        try? fm.removeItem(at:root)
    }
    private func resolve(_ path:String) -> URL? {
        let raw = path.hasPrefix("\\\\?\\") ? String(path.dropFirst(4)) : path
        if let u = try? local(raw) {return u}
        let parts = raw.replacingOccurrences(of:"\\",with:"/").split(separator:"/")
        guard let first = parts.first, first.count == 2, first.last == ":", !parts.contains("..") else {return nil}
        let drive = work.appendingPathComponent("glint-prefix/dosdevices/"+first.lowercased())
        guard (try? fm.destinationOfSymbolicLink(atPath:drive.path)) != nil else {return nil}
        return drive.resolvingSymlinksInPath().appendingPathComponent(parts.dropFirst().joined(separator:"/"))
    }
    // Wine may still be completing its Win32 rename when Darwin reports the new name.
    // Process each ID once and leave the input in place until that handle has settled.
    private let operations = MacOperations()
    var verifyMove: (([URL],[URL])throws->Void)? {
        get {operations.verifyMove}
        set {operations.verifyMove = newValue}
    }
    private var consumed = Set<String>()
    fileprivate static func publish(_ bytes:Data, _ url:URL) {
        let stage = url.appendingPathExtension("writing")
        do {
            try bytes.write(to:stage)
            if rename(stage.path,url.path) != 0 { try? fm.removeItem(at:stage) }
        } catch { try? fm.removeItem(at:stage) }
    }
    private func drain() {
        guard let files = try? fm.contentsOfDirectory(atPath:inbox.path) else {return}
        for id in files where id.range(of:"^(op-)?[0-9]+-[0-9]+$",options:.regularExpression) != nil {
            let file = inbox.appendingPathComponent(id)
            guard !consumed.contains(id) else {continue}
            if id.hasPrefix("op-") {
                // Do not move or unlink this directory entry while Wine completes MoveFileEx.
                // Win32 can report ERROR_NOT_ENOUGH_MEMORY after a successful rename if
                // the receiver has already moved the request, losing the undo receipt.
                consumed.insert(id)
                let reply = root.appendingPathComponent(id)
                reader.asyncAfter(deadline:.now()+0.04) { [weak self] in
                    guard let self else {return}
                    self.operations.process(file) { data in Self.publish(data,reply) }
                }
                reader.asyncAfter(deadline:.now()+1) { [weak self] in
                    do {
                        try fm.removeItem(at:file)
                        self?.consumed.remove(id)
                    } catch {
                        // Never run a completed request a second time.
                        if !fm.fileExists(atPath:file.path) {self?.consumed.remove(id)}
                    }
                }
                continue
            }
            guard let data = try? Data(contentsOf:file),data.count <= 262144,
                  let req = try? JSONDecoder().decode(Request.self,from:data) else {continue}
            consumed.insert(id)
            reader.asyncAfter(deadline:.now()+1) { [weak self] in
                try? fm.removeItem(at:file)
                self?.consumed.remove(id)
            }
            let reply = root.appendingPathComponent(id)
            guard let url = resolve(req.path) else {Self.publish(Data(),reply);continue}
            if req.kind == "preview" && movies.contains(url.pathExtension.lowercased()) {
                DispatchQueue.main.async { [weak self] in
                    guard let self else {return}
                    for session in self.sessions.values {session.pauseForSpace()}
                    self.preview.play(url)
                }
            } else if req.kind == "thumb", (16...1024).contains(req.size) {
                jobs.addOperation {
                    autoreleasepool {
                        let regular = (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true
                        let blob = regular ? thumbnail(url,edge:req.size) : Data()
                        Self.publish(blob,reply)
                    }
                }
            }
        }
    }
}
import CoreServices

private func favorites() -> [URL] {
    guard let list = LSSharedFileListCreate(nil, kLSSharedFileListFavoriteItems.takeUnretainedValue(), nil)?.takeRetainedValue(),
          let items = LSSharedFileListCopySnapshot(list, nil)?.takeRetainedValue() as? [LSSharedFileListItem] else {return []}
    let flags = UInt32(kLSSharedFileListNoUserInteraction | kLSSharedFileListDoNotMountVolumes)
    return items.compactMap { item in
        guard let u = LSSharedFileListItemCopyResolvedURL(item, flags, nil)?.takeRetainedValue() else {return nil}
        let url = u as URL
        return url.isFileURL && url.hasDirectoryPath ? url : nil
    }
}

func winePath(_ url:URL) -> String {
    "Z:" + url.path.replacingOccurrences(of:"/",with:"\\")
}

private func writePlaces(_ root:URL) {
    let home = fm.homeDirectoryForCurrentUser
    let standards = ["","Desktop","Downloads","Documents","Music","Pictures","Movies"]
    var used = Set(standards.map {home.appendingPathComponent($0).standardizedFileURL.path})
    var places = [[String]]()
    func add(_ u:URL, name:String? = nil) {
        let path = u.standardizedFileURL.path
        guard path != "/", !path.hasPrefix("/System/Volumes/"),
              !used.contains(path), (try? u.resourceValues(forKeys:[.isDirectoryKey]).isDirectory) == true else {return}
        used.insert(path)
        places.append([name ?? fm.displayName(atPath:path),winePath(u)])
    }
    for url in favorites() { add(url) }
    add(URL(fileURLWithPath:"/Applications"))
    add(home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs"), name:"iCloud Drive")
    let cloud = home.appendingPathComponent("Library/CloudStorage")
    for url in (try? fm.contentsOfDirectory(at:cloud,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)) ?? [] { add(url) }
    if let data = try? JSONSerialization.data(withJSONObject:places) {
        MediaService.publish(data,root.appendingPathComponent("places.json"))
    }
}

private func volumeInfo(_ url:URL) -> [String:Any] {
    let p = Process(), output = Pipe()
    p.executableURL = URL(fileURLWithPath:"/usr/sbin/diskutil")
    p.arguments = ["info","-plist",url.path]
    p.standardOutput = output
    p.standardError = FileHandle.nullDevice
    do {
        try p.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return try PropertyListSerialization.propertyList(from:data,format:nil) as? [String:Any] ?? [:]
    } catch { return [:] }
}

private func writeVolumes(_ root:URL) {
    let keys: Set<URLResourceKey> = [.volumeLocalizedNameKey,.volumeIsBrowsableKey,.volumeIsLocalKey]
    let all = fm.mountedVolumeURLs(includingResourceValuesForKeys:Array(keys),options:.skipHiddenVolumes) ?? []
    var rows = [[Any]]()
    var seen = Set<String>()
    for url in [URL(fileURLWithPath:"/")] + all {
        let path = url.path
        guard (path == "/" || url.deletingLastPathComponent().path == "/Volumes"),
              seen.insert(path).inserted else {continue}
        let meta = try? url.resourceValues(forKeys:keys)
        guard path == "/" || meta?.volumeIsBrowsable != false else {continue}
        let local = meta?.volumeIsLocal != false
        let info = local ? volumeInfo(url) : [:]
        if info["BusProtocol"] as? String == "Disk Image" {continue}
        let name = info["VolumeName"] as? String ?? meta?.volumeLocalizedName ?? url.lastPathComponent
        let fs = (info["FilesystemType"] as? String ?? (local ? "" : "Network")).uppercased()
        let stats = local ? try? fm.attributesOfFileSystem(forPath:path) : nil
        let total = (stats?[.systemSize] as? NSNumber)?.uint64Value ?? 0
        let free = (stats?[.systemFreeSize] as? NSNumber)?.uint64Value ?? 0
        rows.append([winePath(url),name,fs,total,min(free,total)])
    }
    if let data = try? JSONSerialization.data(withJSONObject:rows) {
        MediaService.publish(data,root.appendingPathComponent("volumes.json"))
    }
}

// All access to the AVPlayer is serialized on the main run loop. A slow panel
// can drop frames but cannot queue a movie's worth of pictures in memory.
private final class PanelPlayer {
    static let context = CIContext(options:[.cacheIntermediates:false])
    let dir:URL, packet:URL, video:Bool
    let source:URL?
    var player:AVPlayer?
    var output:AVPlayerItemVideoOutput?
    var nextHeartbeat = Date.distantPast
    var deadline = Date().addingTimeInterval(10)
    var seekVersion = 0.0
    var lastCommand = ""
    var edge = 480.0
    var ended = false, failed = false, triedFallback = false
    var observer:NSObjectProtocol?
    var converter:Process?
    var transform = CGAffineTransform.identity
    var hasAudio = false
    var initialized = false
    var sentFrame = false
    var needsUpdate = true
    var lastRead = Date()
    init(_ dir:URL, _ url:URL?, _ video:Bool) {
        self.dir = dir
        packet = dir.appendingPathComponent("packet")
        self.video = video
        source = url
        guard let url, (try? url.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true else {
            failed = true; return
        }
        load(url)
    }
    func load(_ url:URL) {
        let item = AVPlayerItem(url:url)
        if video {
            let sink = AVPlayerItemVideoOutput(pixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA])
            item.add(sink)
            output = sink
        }
        player = AVPlayer(playerItem:item)
        deadline = Date().addingTimeInterval(10)
        initialized = false
        sentFrame = false
        lastCommand = ""
        seekVersion = 0
        observer = NotificationCenter.default.addObserver(forName:.AVPlayerItemDidPlayToEndTime,object:item,queue:.main) { [weak self] _ in
            self?.ended = true
        }
    }
    func stop() {
        if let observer {NotificationCenter.default.removeObserver(observer)}
        observer = nil
        player?.pause()
        player?.replaceCurrentItem(with:nil)
        player = nil
        output = nil
        if let p = converter, p.isRunning {p.terminate()}
        converter = nil
    }
    func fallback() {
        stop()
        guard !triedFallback, let url = source, let ff = tool("ffmpeg"), video else {failed = true;return}
        triedFallback = true
        let tmp = dir.appendingPathComponent("compatible.mp4")
        let p = Process()
        p.executableURL = ff
        p.arguments = ["-nostdin","-v","error","-protocol_whitelist","file","-format_whitelist",formats,
            "-threads","2","-i",url.path,"-map","0:v:0","-map","0:a:0?","-sn","-dn",
            "-vf","scale=960:960:force_original_aspect_ratio=decrease:force_divisible_by=2",
            "-threads","2","-c:v","libx264","-preset","veryfast","-pix_fmt","yuv420p",
            "-c:a","aac","-fs","134217728",tmp.path]
        p.standardError = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        do {try p.run()} catch {failed = true;return}
        converter = p
        deadline = Date().addingTimeInterval(16)
    }
    func pauseForSpace() {
        player?.pause()
        needsUpdate = true
    }
    func apply(_ player:AVPlayer) {
        guard let command = try? String(contentsOf:dir.appendingPathComponent("command"),encoding:.utf8),
              command != lastCommand else {return}
        let c = command.split(separator:" ").compactMap {Double($0)}.filter(\.isFinite)
        guard c.count == 7 else {return}
        lastCommand = command
        needsUpdate = true
        player.volume = Float(min(1,max(0,c[1])))
        player.isMuted = c[2] != 0
        edge = min(960,max(160,c[6]))
        if seekVersion != c[4] {
            seekVersion = c[4]
            ended = false
            player.seek(to:CMTime(seconds:max(0,c[5]),preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero)
        }
        if c[0] == 0 {player.pause()}
        else {player.playImmediately(atRate:Float(min(4,max(0.1,c[3]))))}
    }
    func picture(_ time:CMTime) -> Data? {
        guard let output, output.hasNewPixelBuffer(forItemTime:time),
              let pixel = output.copyPixelBuffer(forItemTime:time,itemTimeForDisplay:nil) else {return nil}
        let image = CIImage(cvPixelBuffer:pixel).transformed(by:transform)
        let scale = min(1,edge / max(image.extent.width,image.extent.height))
        let resized = image.transformed(by:CGAffineTransform(scaleX:scale,y:scale))
        return Self.context.jpegRepresentation(of:resized,colorSpace:CGColorSpaceCreateDeviceRGB(),options:[:])
    }
    func tick() -> Bool {
        guard fm.fileExists(atPath:dir.path) else {return false}
        let now = Date()
        if fm.fileExists(atPath:packet.path) {
            if now.timeIntervalSince(lastRead) > 5 {stop();failed = true}
            return true
        }
        lastRead = now
        if failed {
            stop()
            MediaService.publish(Data("error".utf8),packet)
            return true
        }
        if let proc = converter {
            if !proc.isRunning {
                converter = nil
                let tmp = dir.appendingPathComponent("compatible.mp4")
                if proc.terminationStatus == 0, let n = try? tmp.resourceValues(forKeys:[.fileSizeKey]).fileSize, n < 134217728 {
                    load(tmp)
                } else {failed = true}
            } else if now >= deadline {stop();failed = true}
            else if now > nextHeartbeat {
                MediaService.publish(Data("waiting".utf8),packet)
                nextHeartbeat = now.addingTimeInterval(0.5)
            }
            return true
        }
        guard let player, let item = player.currentItem else {failed = true;return true}
        if item.status == .failed || player.status == .failed {fallback();return true}
        guard item.status == .readyToPlay, item.duration.seconds.isFinite else {
            if now >= deadline {fallback()}
            return true
        }
        if !initialized {
            hasAudio = item.tracks.contains {$0.assetTrack?.mediaType == .audio}
            if video {
                guard let track = item.tracks.compactMap({$0.assetTrack}).first(where:{$0.mediaType == .video}) else {fallback();return true}
                transform = track.preferredTransform
            }
            initialized = true
            deadline = now.addingTimeInterval(3)
        }
        apply(player)
        let time = player.currentTime()
        guard time.seconds.isFinite else {return true}
        let jpeg = picture(time)
        if jpeg != nil {sentFrame = true}
        if video && !sentFrame {
            if now > deadline {fallback()}
            return true
        }
        guard jpeg != nil || needsUpdate || ended || now >= nextHeartbeat else {return true}
        let size = item.presentationSize
        var data = Data("\(item.duration.seconds) \(size.width) \(size.height) \(hasAudio ? 1:0) \(time.seconds) \(player.rate != 0 ? 1:0) \(ended ? 1:0)\n".utf8)
        if let jpeg {data.append(jpeg)}
        MediaService.publish(data,packet)
        nextHeartbeat = now.addingTimeInterval(player.rate == 0 ? 1:0.1)
        needsUpdate = false
        if ended {lastCommand = ""; ended = false; try? fm.removeItem(at:dir.appendingPathComponent("command"))}
        return true
    }
}
