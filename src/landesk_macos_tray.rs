use hbb_common::{config::Config, libc};
use std::{
    fs::{File, OpenOptions},
    io,
    os::unix::{fs::OpenOptionsExt, io::AsRawFd},
};

pub fn lock() -> io::Result<Option<File>> {
    lock_named("tray.lock")
}

fn lock_named(name: &str) -> io::Result<Option<File>> {
    // Both launchd and the GUI need the same persistent inode. Cleaning /tmp
    // can unlink a live lock and let a second process lock its replacement.
    let dir = Config::path("");
    std::fs::create_dir_all(&dir)?;
    let file = OpenOptions::new()
        .read(true)
        .write(true)
        .create(true)
        .mode(0o600)
        .custom_flags(libc::O_NOFOLLOW | libc::O_CLOEXEC)
        .open(dir.join(name))?;
    // Keep the inode in place: unlinking it would let another process lock a new file.
    if unsafe { libc::flock(file.as_raw_fd(), libc::LOCK_EX | libc::LOCK_NB) } == 0 {
        return Ok(Some(file));
    }
    let error = io::Error::last_os_error();
    if error.kind() == io::ErrorKind::WouldBlock {
        Ok(None)
    } else {
        Err(error)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn tray_survives_tmp_cleanup_and_releases_on_exit() {
        let name = format!("landesk-tray-test-{}", std::process::id());
        let path = std::path::Path::new("/tmp").join(&name);
        File::create_new(&path).unwrap();
        let first = lock_named(&name).unwrap().unwrap();
        // Simulate macOS cleaning /tmp while the first process still owns the tray.
        std::fs::remove_file(path).unwrap();
        assert!(lock_named(&name).unwrap().is_none());
        drop(first);
        assert!(lock_named(&name).unwrap().is_some());
        std::fs::remove_file(Config::path(&name)).unwrap();
    }
}
