import Cocoa
import AVKit
let fm = FileManager.default
let work = URL(fileURLWithPath:fm.currentDirectoryPath)
struct Issue:Error { init(_ m:String){} }
func local(_ raw:String)throws->URL {URL(fileURLWithPath:String(raw.dropFirst(2)))}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let service = try MediaService()
let files = ["Đoạn phim 01.mp4","Portrait.mov","Demo.mkv","Old.avi","Đoạn phim 01.mp4","Portrait.mov","Đoạn phim 01.mp4"]
var results = [Bool]()
func step(_ i:Int) {
    if i == files.count {
        service.stop()
        print("playback",results)
        exit(results.allSatisfy{$0} ? 0:1)
    }
    let url = work.appendingPathComponent("Samples/"+files[i])
    let data = try! JSONSerialization.data(withJSONObject:["path":"Z:"+url.path,"size":0,"kind":"preview"])
    try! data.write(to:service.root.appendingPathComponent("in/999-"+String(i)),options:.atomic)
    DispatchQueue.main.asyncAfter(deadline:.now()+1.85){
        let candidates=app.windows.filter {$0.title==files[i]}
        print("matches",candidates.map {($0.isVisible,($0.contentView as? AVPlayerView)?.player != nil)})
        if let w=candidates.first(where:{$0.isVisible}), let player=(w.contentView as? AVPlayerView)?.player {
            let t = player.currentTime().seconds
            let size = player.currentItem?.presentationSize ?? .zero
            print(files[i],t,size)
            let evt = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:w.windowNumber,context:nil,characters:" ",charactersIgnoringModifiers:" ",isARepeat:false,keyCode:i==1 ? 53:49)!
            w.sendEvent(evt)
            results.append(t>0.10 && size.width>0 && !w.isVisible && player.rate==0)
        } else {
            let list = CGWindowListCopyWindowInfo([.excludeDesktopElements],0) as? [[String:Any]] ?? []
            let ok = list.contains { ($0[kCGWindowName as String] as? String) == ("Glint · "+files[i]) }
            print(files[i],"ffplay window",ok)
            results.append(ok && [2,3].contains(i))
            service.preview.stop()
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+0.25){step(i+1)}
    }
}
DispatchQueue.main.async{ step(0) }
app.run()
