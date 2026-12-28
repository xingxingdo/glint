//! Optional native media service, available only inside the Mac launcher.
use crate::thumbs::{Outcome, Pixels, straighten_alpha};
use std::fs;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, Instant};

fn send(root: &Path, kind: &str, path: &Path, size: u32) -> Option<PathBuf> {
    static NEXT: AtomicU64 = AtomicU64::new(0);
    let id = format!("{}-{}", std::process::id(), NEXT.fetch_add(1, Ordering::Relaxed));
    let tmp = root.join(format!("{id}.tmp"));
    let req = serde_json::json!({"kind":kind,"path":path.to_str()?,"size":size});
    fs::write(&tmp, req.to_string()).ok()?;
    fs::rename(tmp, root.join("in").join(&id)).ok()?;
    Some(root.join(id))
}

/// Forward Space on a local movie to the Mac player.
pub fn preview(path: &Path) -> bool {
    let Some(root) = std::env::var_os("GLINT_MAC_MEDIA") else { return false };
    let ext = path.extension().and_then(|s| s.to_str()).unwrap_or_default().to_ascii_lowercase();
    matches!(ext.as_str(), "mp4"|"mov"|"m4v"|"avi"|"mkv"|"webm"|"wmv"|"mpeg"|"mpg"|"ts"|"mts"|"m2ts"|"flv"|"3gp"|"ogv"|"vob"|"mxf")
        && !crate::archive::is_inside(&path.to_string_lossy())
        && send(Path::new(&root), "preview", path, 0).is_some()
}

fn pixels(reply: &Path) -> Option<Pixels> {
    let mut data = Vec::new();
    fs::File::open(reply).ok()?.take(4 * 1024 * 1024 + 9).read_to_end(&mut data).ok()?;
    let width = u32::from_le_bytes(data.get(..4)?.try_into().ok()?);
    let height = u32::from_le_bytes(data.get(4..8)?.try_into().ok()?);
    if !(1..=1024).contains(&width) || !(1..=1024).contains(&height)
        || data.len() != 8 + (width * height * 4) as usize {
        return None;
    }
    let mut bgra = data.split_off(8);
    straighten_alpha(&mut bgra);
    Some(Pixels { width, height, bgra })
}

pub(crate) fn thumbnail(path: &Path, size: u32, lookup: bool) -> Option<Outcome> {
    let root = std::env::var_os("GLINT_MAC_MEDIA")?;
    if lookup {
        return Some(Outcome::NotCached);
    }
    let start = Instant::now();
    let reply = send(Path::new(&root), "thumb", path, size.clamp(16, 1024))?;
    while !reply.exists() && start.elapsed() < Duration::from_secs(15) {
        std::thread::sleep(Duration::from_millis(16));
    }
    let image = pixels(&reply);
    let _ = fs::remove_file(reply);
    image.map(|pixels| Outcome::Found { pixels, ms: start.elapsed().as_secs_f32() * 1000.0 })
}

/// Only a launcher with a native service can supply Mac paths and volumes.
pub fn enabled() -> bool {
    static MAC: std::sync::OnceLock<bool> = std::sync::OnceLock::new();
    *MAC.get_or_init(|| std::env::var_os("GLINT_MAC_MEDIA").is_some())
}

/// Presentation only. Keep the original path for Glint's identity and filesystem operations.
pub fn display_path(path: &str) -> String {
    if enabled() {
        if let Some(tail) = path.strip_prefix("Z:\\").or_else(|| path.strip_prefix("z:\\")) {
            return format!("/{}", tail.replace('\\', "/"));
        }
        if path == "This PC" { return "This Mac".into(); }
    }
    path.to_owned()
}

/// Accept the path shown in the address bar, including home-relative paths.
pub fn input_path(text: &str) -> String {
    if enabled() {
        if text.eq_ignore_ascii_case("This Mac") { return "This PC".into(); }
        if text.starts_with('/') { return format!("Z:{}", text.replace('/', "\\")); }
        if (text == "~" || text.starts_with("~/")) && let Ok(home) = std::env::var("GLINT_MAC_HOME") {
            return format!("{home}{}", text[1..].replace('/', "\\"));
        }
    }
    text.to_owned()
}

/// Extra shortcuts beyond the standard folders. The manifest belongs to this launch.
pub fn places() -> &'static [(String, String)] {
    static PLACES: std::sync::OnceLock<Vec<(String, String)>> = std::sync::OnceLock::new();
    PLACES.get_or_init(|| {
        std::env::var_os("GLINT_MAC_MEDIA")
            .and_then(|root| fs::read(Path::new(&root).join("places.json")).ok())
            .and_then(|data| serde_json::from_slice(&data).ok()).unwrap_or_default()
    })
}
