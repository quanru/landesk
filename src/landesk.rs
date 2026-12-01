//! Product configuration around the upstream native direct-IP implementation.
//! No legacy SubnetDesk messages, credentials, or migration are loaded here.

use hbb_common::{config, ResultType};
use std::sync::Once;

pub fn initialize() {
    static INIT: Once = Once::new();
    INIT.call_once(|| {
        // The previous product used LocalDesk. This name isolates both the
        // desktop configuration and the mobile configuration filenames.
        *config::APP_NAME.write().unwrap() = "LanDesk".to_owned();
        #[cfg(target_os = "macos")]
        {
            *config::ORG.write().unwrap() = "dev.quanru".to_owned();
        }
        let mut fixed = config::OVERWRITE_SETTINGS.write().unwrap();
        for (key, value) in [
            ("direct-server", "Y"),
            ("allow-websocket", "N"),
            ("allow-auto-update", "N"),
            ("enable-tcp-punch", "N"),
            ("enable-udp-punch", "N"),
            ("enable-ipv6-punch", "N"),
            ("enable-webrtc", "N"),
            ("enable-trusted-devices", "N"),
            ("force-always-relay", "N"),
            ("api-server", ""),
            ("custom-rendezvous-server", ""),
            ("relay-server", ""),
        ] {
            fixed.insert(key.to_owned(), value.to_owned());
        }
        drop(fixed);
        let mut hard = config::HARD_SETTINGS.write().unwrap();
        for key in ["disable-account", "disable-ab"] {
            hard.insert(key.to_owned(), "Y".to_owned());
        }
        drop(hard);
        let mut builtins = config::BUILTIN_SETTINGS.write().unwrap();
        for key in ["hide-server-settings", "hide-proxy-settings",
                    "hide-websocket-settings", "disable-change-id"] {
            builtins.insert(key.to_owned(), "Y".to_owned());
        }
        builtins.insert("register-device".to_owned(), "N".to_owned());
        builtins.insert("allow-deep-link-server-settings".to_owned(), "N".to_owned());
        builtins.insert("allow-deep-link-password".to_owned(), "N".to_owned());
        drop(builtins);
        config::OVERWRITE_LOCAL_SETTINGS.write().unwrap()
            .insert("enable-check-update".to_owned(), "N".to_owned());
    });
}

/// Forwarding must not turn an authenticated private peer into a public proxy.
/// The checked address is passed directly to connect, without DNS re-resolution.
pub async fn connect_forward(address: &str) -> std::io::Result<hbb_common::tokio::net::TcpStream> {
    let normalized = address.strip_prefix("localhost:")
        .map(|port| format!("127.0.0.1:{port}"));
    let address = normalized.as_deref().unwrap_or(address);
    let target = crate::landesk_native_policy::endpoint(address, 0)
        .map_err(|reason| std::io::Error::new(std::io::ErrorKind::PermissionDenied, reason))?;
    hbb_common::tokio::net::TcpStream::connect(target).await
}

pub async fn connect_peer(address: &str) -> ResultType<hbb_common::Stream> {
    let target = crate::landesk_native_policy::endpoint(address, 21118)
        .map_err(|reason| hbb_common::anyhow::anyhow!(reason))?;
    let socket = hbb_common::timeout(config::CONNECT_TIMEOUT,
        hbb_common::tokio::net::TcpStream::connect(target)).await??;
    socket.set_nodelay(true)?;
    let local = socket.local_addr()?;
    Ok(hbb_common::Stream::from(socket, local))
}

pub fn direct_port() -> u16 {
    config::Config::get_option("direct-access-port").parse::<u16>()
        .ok().filter(|port| *port != 0).unwrap_or(21118)
}

pub fn online_service_disabled<T>() -> ResultType<T> {
    hbb_common::bail!("Online services are disabled in LanDesk")
}

// iOS is an outgoing-only client. The desktop interface API is unavailable there.
#[cfg(target_os = "ios")]
pub fn local_endpoints() -> Vec<String> { Vec::new() }

/// Addresses advertised to the user, independently of the internal peer ID.
#[cfg(not(target_os = "ios"))]
pub fn local_endpoints() -> Vec<String> {
    let mut addresses = Vec::new();
    let port = direct_port();
    for interface in default_net::get_interfaces() {
        for network in interface.ipv4 {
            let ip = std::net::IpAddr::V4(network.addr);
            if !ip.is_loopback() && crate::landesk_native_policy::allowed_ip(ip) {
                addresses.push(std::net::SocketAddr::new(ip, port).to_string());
            }
        }
        for network in interface.ipv6 {
            let ip = std::net::IpAddr::V6(network.addr);
            // Link-local IPv6 needs an interface scope, which the input does not yet expose.
            if network.addr.segments()[0] & 0xfe00 == 0xfc00 {
                addresses.push(std::net::SocketAddr::new(ip, port).to_string());
            }
        }
    }
    addresses.sort();
    addresses.dedup();
    addresses
}

static LISTENING: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

pub fn set_listening(value: bool) {
    LISTENING.store(value, std::sync::atomic::Ordering::Relaxed);
}

pub fn listening() -> i64 {
    i64::from(LISTENING.load(std::sync::atomic::Ordering::Relaxed))
}

/// The GUI hosts the native server directly; it still needs its own status item.
#[cfg(target_os = "macos")]
pub fn start_macos_tray(args: &[String]) {
    if args.is_empty() && !crate::check_process("--tray", true) {
        if let Err(err) = crate::run_me(vec!["--tray"]) {
            hbb_common::log::error!("Failed to start LanDesk menu-bar icon: {err}");
        }
    }
}

/// The peer file contains the encrypted remembered password. Keep it opaque.
#[cfg(feature = "flutter")]
pub fn change_peer_ip(old: &str, new: &str) -> Result<(), &'static str> {
    use crate::client::Interface;
    use hbb_common::sodiumoxide::base64;

    let path = |id: &str| -> Result<std::path::PathBuf, &'static str> {
        crate::landesk_native_policy::endpoint(id, 21118)
            .map_err(|_| "Enter a private IP address")?;
        let name = if id.contains(':') {
            format!("base64_{}", base64::encode(id, base64::Variant::Original))
        } else {
            id.to_owned()
        };
        Ok(config::Config::path("peers").join(format!("{name}.toml")))
    };
    let source = path(old)?;
    let destination = path(new)?;
    if old == new {
        return Ok(());
    }
    if crate::flutter::sessions::get_sessions().iter().any(|s| {
        let id = s.get_id();
        id == old || id == new
    }) {
        return Err("Disconnect before changing the IP address");
    }
    let mut favorites = config::LocalConfig::get_fav();
    if favorites.iter().any(|id| id == new) {
        return Err("This address is already saved");
    }
    move_saved_peer(&source, &destination)?;
    if let Some(id) = favorites.iter_mut().find(|id| id.as_str() == old) {
        *id = new.to_owned();
        config::LocalConfig::set_fav(favorites);
    }
    if config::LocalConfig::get_remote_id() == old {
        config::LocalConfig::set_remote_id(new);
    }
    Ok(())
}

#[cfg(any(feature = "flutter", test))]
fn move_saved_peer(source: &std::path::Path, destination: &std::path::Path) -> Result<(), &'static str> {
    // Link first so an existing destination can never be overwritten.
    std::fs::hard_link(source, destination).map_err(|e| match e.kind() {
        std::io::ErrorKind::AlreadyExists => "This address is already saved",
        _ => "Could not move the saved computer",
    })?;
    if std::fs::remove_file(source).is_err() {
        if let Err(e) = std::fs::remove_file(destination) {
            hbb_common::log::error!("Failed to roll back peer address change: {e}");
        }
        return Err("Could not move the saved computer");
    }
    Ok(())
}

#[cfg(test)]
mod saved_peer_tests {
    #[test]
    fn changing_ip_preserves_password_and_refuses_to_replace_another_peer() {
        use std::fs;
        let dir = std::env::temp_dir().join(uuid::Uuid::new_v4().to_string());
        fs::create_dir(&dir).unwrap();
        let old = dir.join("192.168.1.2.toml");
        let new = dir.join("192.168.1.3.toml");
        let occupied = dir.join("192.168.1.4.toml");
        fs::write(&old, b"password = [1, 2, 3]").unwrap();
        fs::write(&occupied, b"password = [4]").unwrap();
        super::move_saved_peer(&old, &new).unwrap();
        assert!(!old.exists());
        assert!(super::move_saved_peer(&new, &occupied).is_err());
        assert_eq!(fs::read(&new).unwrap(), b"password = [1, 2, 3]");
        assert_eq!(fs::read(&occupied).unwrap(), b"password = [4]");
        fs::remove_dir_all(dir).unwrap();
    }
}
