import Foundation

/// Where daber keeps files on disk. User-authored config lives in
/// ~/.config/daber; everything else lives under ~/Library. Never /tmp or
/// ~/Documents. Directories are owner-only (0700).
package enum Paths {
    /// `$XDG_CONFIG_HOME/daber`, default `~/.config/daber` — the files a user
    /// edits and may keep in dotfiles: settings and the dictionary.
    static var config: URL {
        if let xdg = ProcessInfo.processInfo.environment["XDG_CONFIG_HOME"], xdg.hasPrefix("/") {
            return URL(fileURLWithPath: xdg, isDirectory: true).appendingPathComponent("daber", isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/daber", isDirectory: true)
    }

    /// `~/Library/Application Support/daber` — model weights and tokenizers.
    /// Not Caches: the system purges that under disk pressure, which would
    /// mean a surprise multi-GB download.
    static var appSupport: URL { library("Application Support/daber") }

    /// `~/Library/Logs/daber` — the app's stdout/stderr.
    static var logs: URL { library("Logs/daber") }

    /// `~/Library/Caches/daber` — debug output such as `--dump-wav`.
    package static var caches: URL { library("Caches/daber") }

    /// `settings.json` in `config`: preferences, read and written by `SettingsStore`.
    static var settingsFile: URL { config.appendingPathComponent("settings.json") }

    /// `dictionary` in `config`: the user's words and what each replaces, a
    /// plain-text table. No extension, so it reads as a name, not a format.
    static var dictionaryFile: URL { config.appendingPathComponent("dictionary") }

    /// `dictionary.json` in `config`: the old format, converted once at
    /// startup by `DictionaryMigration`.
    static var legacyDictionaryFile: URL { config.appendingPathComponent("dictionary.json") }

    /// `history.json` in `appSupport`: the latest dictations (ADR-006).
    static var historyFile: URL { appSupport.appendingPathComponent("history.json") }

    /// The app's stdout.
    static var daemonOutLog: URL { logs.appendingPathComponent("daber.out.log") }

    /// The app's stderr.
    static var daemonErrLog: URL { logs.appendingPathComponent("daber.err.log") }

    /// Where `--dump-wav` writes the most recent capture.
    package static var dumpWav: URL { caches.appendingPathComponent("last-capture.wav") }

    /// Where the `daber` command lives on `PATH`: a symlink to the executable
    /// inside Daber.app, or something else of the user's.
    static let commandLineLink = URL(fileURLWithPath: "/usr/local/bin/daber")

    /// Held with `flock` by the running dictation loop, so the app and a
    /// foreground `daber` never both listen to the hotkey. In Application
    /// Support, not Caches, because `daber install --uninstall` removes Caches.
    static var instanceLock: URL { appSupport.appendingPathComponent("daber.lock") }

    /// `~/Documents`. The model cache must not resolve under it.
    static var documents: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Documents")
    }

    /// Takes over the settings, dictionary and models from when this app was
    /// called Parrot. Runs before anything else reads or creates a directory.
    ///
    /// Another app, humanitas-labs/parrot, uses the same directories. Only
    /// ours keeps tinyasr models there, so without them nothing is touched.
    package static func moveFromParrot() {
        moveFromParrot(
            config: (config.deletingLastPathComponent().appendingPathComponent("parrot"), config),
            appSupport: (library("Application Support/parrot"), appSupport)
        )
    }

    /// The models move last: they are the sign that there is something left
    /// to move, so a run that was cut short finishes next time.
    static func moveFromParrot(config: (old: URL, new: URL), appSupport: (old: URL, new: URL)) {
        guard fileType(appSupport.old.appendingPathComponent("models/tinyasr").path) == .typeDirectory else { return }
        for (old, new) in [config, appSupport] where fileType(old.path) != nil && fileType(new.path) == nil {
            do {
                try FileManager.default.moveItem(at: old, to: new)
            } catch {
                Log.warning("couldn't move \(old.path) to \(new.path): \(error)")
            }
        }
    }

    /// Creates `dir` if needed and restricts it to the owner. Refuses a path
    /// that exists but isn't a real directory (e.g. a symlink).
    @discardableResult
    package static func prepareDirectory(_ dir: URL) throws -> URL {
        let fm = FileManager.default
        if let type = fileType(dir.path) {
            guard type == .typeDirectory else { throw PathError.notADirectory(dir.path) }
        } else {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        }
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        return dir
    }

    /// Creates `file` empty at 0600 if missing, or tightens an existing one.
    /// Refuses a symlink or anything else that isn't a regular file.
    @discardableResult
    package static func preparePrivateFile(_ file: URL) throws -> URL {
        let fm = FileManager.default
        if let type = fileType(file.path) {
            guard type == .typeRegular else { throw PathError.notARegularFile(file.path) }
        } else {
            // O_EXCL | O_NOFOLLOW: never write through a link planted after the check.
            let fd = open(file.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
            guard fd >= 0 else { throw PathError.notARegularFile(file.path) }
            close(fd)
        }
        try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return file
    }

    /// The type of the item at `path` without following symlinks, or nil if
    /// nothing is there.
    static func fileType(_ path: String) -> FileAttributeType? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        return attrs[.type] as? FileAttributeType
    }

    private static func library(_ sub: String) -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent(sub, isDirectory: true)
    }
}

enum PathError: Error, CustomStringConvertible {
    case notADirectory(String)
    case notARegularFile(String)

    var description: String {
        switch self {
        case .notADirectory(let p): return "\(p) exists but is not a directory"
        case .notARegularFile(let p): return "\(p) is a symlink or not a regular file"
        }
    }
}
