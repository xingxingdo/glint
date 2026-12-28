//! The Mac helper decodes the file. Each player has its own inbox and at most
//! one pending JPEG. Dropping the view disconnects the commands and stops sound.
use super::{Command, Engine, Event, Facts, Frame, Kind, Link, Opened, PlayError, Slot, bgra_image};
use std::{fs, io, path::{Path, PathBuf}, sync::{Arc, atomic::{AtomicU64, Ordering}, mpsc}, time::{Duration, Instant}};

struct MacEngine {
    commands: mpsc::Sender<Command>,
    slot: Arc<Slot>,
}

impl Engine for MacEngine {
    fn send(&self, cmd: Command) {
        let _ = self.commands.send(cmd);
    }
    fn take_frame(&self) -> Option<Frame> {
        self.slot.frame.lock().ok()?.take()
    }
}

pub(super) fn open(root: PathBuf, path: PathBuf, kind: Kind) -> Opened {
    static NEXT: AtomicU64 = AtomicU64::new(0);
    let dir = root.join(format!("player-{}-{}", std::process::id(), NEXT.fetch_add(1, Ordering::Relaxed)));
    let (events, heard) = async_channel::unbounded();
    let (commands, rx) = mpsc::channel();
    let slot = Arc::new(Slot::default());
    let link = Link { events: events.clone(), slot: slot.clone() };
    let result = std::thread::Builder::new().name("glint-mac-player".into()).spawn(move || {
        let result = fs::create_dir(&dir).and_then(|()| {
            let status = run(&dir, &path, kind, &link, rx);
            let _ = fs::remove_dir_all(&dir);
            status
        });
        if let Err(e) = result { link.emit(Event::Failed(PlayError::Thread(e))); }
    });
    if let Err(e) = result { let _ = events.try_send(Event::Failed(PlayError::Thread(e))); }
    Opened { engine: Box::new(MacEngine { commands, slot }), events: heard }
}

fn run(dir: &Path, path: &Path, kind: Kind, link: &Link, rx: mpsc::Receiver<Command>) -> io::Result<()> {
    let video = kind == Kind::Video;
    let mut playing = false;
    let mut muted = false;
    let (mut volume, mut rate, mut seek) = (1., 1., 0.);
    let (mut version, mut edge) = (0_u64, 480_u32);
    let mut dirty = true;
    let mut loaded = false;
    let mut last_playing = None;
    let mut last = Instant::now();
    let packet = dir.join("packet");
    fs::write(dir.join("source.tmp"), path.to_string_lossy().as_bytes())?;
    fs::rename(dir.join("source.tmp"), dir.join(if video { "video" } else { "audio" }))?;
    while !link.events.is_closed() {
        if dirty {
            let cmd = format!("{} {volume} {} {rate} {version} {seek} {edge}", u8::from(playing), u8::from(muted));
            fs::write(dir.join("next"), cmd)?;
            dirty = fs::rename(dir.join("next"), dir.join("command")).is_err();
        }
        if let Ok(bytes) = fs::read(&packet) {
            let _ = fs::remove_file(&packet);
            last = Instant::now();
            if bytes == b"error" { return Err(io::Error::other("Media unavailable")); }
            if bytes != b"waiting" {
                let mut lines = bytes.splitn(2, |b| *b == b'\n');
                let fields: Vec<f64> = std::str::from_utf8(lines.next().unwrap_or_default()).unwrap_or_default()
                    .split_whitespace().filter_map(|s| s.parse::<f64>().ok()).filter(|v| v.is_finite()).collect();
                let [duration, w, h, audio, time, running, ended] = fields[..] else {
                    return Err(io::Error::other("Bad media header"));
                };
                if !loaded {
                    link.emit(Event::Loaded(Facts {duration, width: w as u32, height: h as u32, has_audio: audio != 0., has_video: video}));
                    loaded = true;
                }
                if last_playing != Some(running) {
                    link.emit(Event::Playing(running != 0.));
                    last_playing = Some(running);
                }
                link.emit(Event::Time(time));
                if ended != 0. { playing = false; link.emit(Event::Ended); }
                if let Some(jpeg) = lines.next().filter(|b| !b.is_empty())
                    && let Ok(img) = image::load_from_memory_with_format(jpeg, image::ImageFormat::Jpeg)
                {
                    let (width, height) = (img.width(), img.height());
                    let mut bytes = img.into_rgba8().into_raw();
                    for pixel in bytes.chunks_exact_mut(4) { pixel.swap(0, 2); }
                    if let Some(image) = bgra_image(width, height, bytes) {
                        link.show(Frame { image, width, height });
                    }
                }
            }
        }
        if last.elapsed() > Duration::from_secs(20) {
            return Err(io::Error::other("Mac player stopped responding"));
        }
        let delay = if playing || !loaded { 12 } else { 80 };
        match rx.recv_timeout(Duration::from_millis(delay)) {
            Ok(cmd) => {
                dirty = true;
                match cmd {
                    Command::Play => playing = true,
                    Command::Pause => playing = false,
                    Command::Seek(t) => { version += 1; seek = t; }
                    Command::Volume(v) => volume = v,
                    Command::Muted(m) => muted = m,
                    Command::Rate(v) => rate = v,
                    Command::Frame {width, height} => edge = width.max(height).clamp(160, 960),
                }
            }
            Err(mpsc::RecvTimeoutError::Disconnected) => break,
            Err(mpsc::RecvTimeoutError::Timeout) => {}
        }
    }
    Ok(())
}
