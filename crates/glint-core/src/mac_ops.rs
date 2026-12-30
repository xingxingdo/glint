//! File operations for the private session created by the macOS launcher.
use crate::shell::{ClipboardFiles, ClipboardMode, Deleting, Done, Error, FileOp, Performed};
use serde_json::{Value, json};
use std::fs;
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, Instant};

fn root() -> Result<PathBuf, String> {
    std::env::var_os("GLINT_MAC_MEDIA").map(PathBuf::from).ok_or_else(|| "No Mac session".into())
}

pub(crate) fn request(data: Value) -> Result<Value, String> {
    static NEXT: AtomicU64 = AtomicU64::new(0);
    let dir = root()?;
    let id = format!("op-{}-{}", std::process::id(), NEXT.fetch_add(1, Ordering::Relaxed));
    let tmp = dir.join(format!("{id}.tmp"));
    let pending = dir.join("in").join(&id);
    let reply = dir.join(&id);
    fs::write(&tmp, data.to_string()).and_then(|()| fs::rename(tmp, &pending)).map_err(|e| e.to_string())?;
    let start = Instant::now();
    loop {
        if let Ok(bytes) = fs::read(&reply) {
            let _ = fs::remove_file(reply);
            let result: Value = serde_json::from_slice(&bytes).map_err(|e| e.to_string())?;
            return match result["error"].as_str() {
                Some(e) => Err(e.to_owned()),
                None => Ok(result["value"].clone()),
            };
        }
        if !dir.is_dir() || (start.elapsed() > Duration::from_secs(15) && fs::remove_file(&pending).is_ok())
            || start.elapsed() > Duration::from_secs(3600) {
            return Err("macOS did not respond. Check the destination before retrying.".into());
        }
        std::thread::sleep(Duration::from_millis(12));
    }
}

/// Ask the launcher to own the AppKit drag. Only a drop accepted by Glint's
/// own view carries a position (relative to the top left, in Mac points).
///
/// # Errors
/// Returns the launcher's error if the session cannot start.
pub fn drag_out(paths: &[PathBuf], main: bool) -> Result<Option<(i32, i32)>, Error> {
    let result = request(json!({"op":"drag", "paths":paths, "main":main})).map_err(failure)?;
    serde_json::from_value(result).map_err(|e| failure(e.to_string()))
}

/// Return the active Glint selection only in response to a launcher request, without using the clipboard.
pub fn selection(paths: Vec<PathBuf>) {
    let Ok(dir) = root() else { return };
    let Ok(id) = fs::read_to_string(dir.join("read-selection")) else { return };
    let tmp = dir.join("selection.tmp");
    let _ = fs::write(&tmp, json!({"id":id,"paths":paths}).to_string())
        .and_then(|()| fs::rename(tmp, dir.join("selection.json")));
}

pub(crate) fn failure(message: String) -> Error {
    Error::Folder { path: "macOS".into(), error: std::io::Error::other(message) }
}

pub(crate) fn clipboard() -> Result<Option<ClipboardFiles>, Error> {
    let data = request(json!({"op":"clip-get"})).map_err(failure)?;
    let paths: Vec<PathBuf> = serde_json::from_value(data["paths"].clone()).map_err(|e| failure(e.to_string()))?;
    let mode = if data["cut"] == true { ClipboardMode::Cut } else { ClipboardMode::Copy };
    Ok((!paths.is_empty()).then_some(ClipboardFiles { paths, mode }))
}

pub(crate) fn perform(op: FileOp) -> Result<Performed, Error> {
    let kind = match &op {
        FileOp::Copy { .. } | FileOp::CopyInto { .. } | FileOp::Sync { .. } => "copy",
        FileOp::Move { .. } | FileOp::MoveBack { .. } => "move",
        FileOp::Rename { .. } => "rename",
        FileOp::Restore { .. } => "restore",
        FileOp::Delete { how: Deleting::ForGood, .. } | FileOp::Purge { .. } =>
            return Err(failure("Use Move to Trash. Permanent deletion is disabled on Mac.".into())),
        FileOp::Delete { .. } => "trash",
    };
    let pairs: Vec<(PathBuf, PathBuf)> = match op {
        FileOp::Copy { sources, dest } | FileOp::Move { sources, dest } => sources.into_iter().map(|p| {
            let to = dest.join(p.file_name().unwrap_or_default());
            (p, to)
        }).collect(),
        FileOp::Rename { path, name } => {
            let to = path.with_file_name(name);
            vec![(path, to)]
        }
        FileOp::Delete { paths, .. } | FileOp::Purge { paths } =>
            paths.into_iter().map(|p| (p, PathBuf::new())).collect(),
        FileOp::MoveBack { items } | FileOp::Restore { items, .. }
        | FileOp::CopyInto { items } | FileOp::Sync { items } => items.into_iter().map(|b| {
            let to = b.place();
            (b.path, to)
        }).collect(),
    };
    let result = request(json!({"op":kind, "pairs":pairs})).map_err(failure)?;
    let destinations: Vec<PathBuf> = serde_json::from_value(result).map_err(|e| failure(e.to_string()))?;
    if destinations.len() != pairs.len() {
        return Err(failure("Incomplete Mac operation. Check the destination.".into()));
    }
    let items = pairs.into_iter().zip(destinations).map(|((from, _), to)| Done { from, to: Some(to) }).collect();
    Ok(Performed { completed: true, items, uncarried: Vec::new() })
}
