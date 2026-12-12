import Foundation

/// hotd0g access: CarPlay's pairing list, and the wallpaper cache container.
///
/// The pairing file lives in `/private/var/mobile/Library/Preferences`, which
/// the container-scoped `worse_query` extension cannot reach. hotd0g resolves
/// a forged FileProvider item through `siriactionsd`, and for anything under
/// `Library` it grants the *parent directory* by inode rather than trying to
/// bookmark the file itself — a bookmark of that path is refused with EPERM.
///
/// Cache access is the other half. `worse_query` was patched in iOS 27.3
/// beta 2, so on 27.3 RC it can no longer grant the CarPlayWallpaper
/// container and the cache list comes back empty. hotd0g reaches that
/// container through the PhotosFileProvider traversal instead, so
/// `WQAccess` tries this grant first and keeps `worse_query` only as a
/// fallback for builds where the FileProvider carrier is unavailable.
enum Hotd0gAccess {
    /// The single preference file, under the `/private` spelling hotd0g uses.
    static let carPlayPreferencesPath = "/private/var/mobile/Library/Preferences/com.apple.carplay.plist"

    /// A preference plist is small; refuse anything larger than this outright.
    private static let maximumBytes = 4 * 1024 * 1024

    private static let lock = NSLock()
    private static var cachedResult: Result<Data, CCError>?

    /// Non-capturing C callback: the shim takes a plain function pointer, not a
    /// block, and calls it with a NUL-terminated message.
    private static let logBridge: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?) -> Void = { _, message in
        guard let message else { return }
        CCLog.info("hotd0g: \(String(cString: message))")
    }

    private static let loggerInstalled: Void = {
        hd_set_logger(logBridge)
    }()

    /// True once a read has succeeded in this process.
    static var isAvailable: Bool {
        lock.lock(); defer { lock.unlock() }
        if case .success = cachedResult { return true }
        return false
    }

    /// Reads the whole file, or throws. Results are cached for the process: the
    /// first call may build an inode map, and no view refresh should pay twice.
    static func carPlayPreferences() throws -> Data {
        lock.lock(); defer { lock.unlock() }
        if let cachedResult { return try cachedResult.get() }
        let result = read()
        cachedResult = result
        return try result.get()
    }

    /// Drops the cached answer, for an explicit user-driven retry.
    static func invalidate() {
        lock.lock(); defer { lock.unlock() }
        cachedResult = nil
    }

    /// Grants this process access to one already-whitelisted container
    /// directory (`/var/mobile/Containers/Data/Application/<UUID>`, in either
    /// spelling). The grant is process-wide and cannot be scoped or released
    /// the way a `worse_query` handle can, so callers must pass only a
    /// canonical whitelist path and re-verify the directory identity and
    /// identifier afterwards, exactly as `WQAccess` does.
    ///
    /// Returns true only when the shim reports success; the caller still
    /// verifies the directory really opens before trusting it.
    static func grantContainer(at path: String) -> Bool {
        _ = loggerInstalled
        let privatePath = path.hasPrefix("/private/") ? path : "/private" + path
        let result = hd_grant_path(privatePath)
        guard bool(result, "ok") else {
            let stage = string(result, "stage") ?? "?"
            let detail = string(result, "detail") ?? "no detail"
            CCLog.error("hotd0g could not grant \(privatePath) (stage \(stage)): \(detail)")
            return false
        }
        CCLog.info("hotd0g granted \(privatePath)")
        return true
    }

    private static func read() -> Result<Data, CCError> {
        _ = loggerInstalled

        let result = hd_read_file(carPlayPreferencesPath)
        guard bool(result, "ok") else {
            let stage = string(result, "stage") ?? "?"
            let detail = string(result, "detail") ?? "no detail"
            CCLog.error("hotd0g could not read the CarPlay preferences (stage \(stage)): \(detail)")
            return .failure(.templateUnreadable("com.apple.carplay.plist"))
        }
        guard let data = dataValue(result, "data"), !data.isEmpty, data.count <= maximumBytes else {
            CCLog.error("hotd0g returned no usable payload for the CarPlay preferences")
            return .failure(.templateUnreadable("com.apple.carplay.plist"))
        }
        CCLog.info("hotd0g read \(data.count) bytes of the CarPlay preferences")
        return .success(data)
    }

    // MARK: - Bridging helpers
    //
    // The shim returns plain NSDictionary values. A number may arrive as
    // NSNumber or as a native Swift type depending on how it bridges, and a
    // blob may arrive as NSData or Data; accept both rather than reporting a
    // successful read as a failure.

    private static func bool(_ dictionary: [String: Any], _ key: String) -> Bool {
        guard let value = dictionary[key] else { return false }
        if let number = value as? NSNumber { return number.boolValue }
        if let flag = value as? Bool { return flag }
        if let integer = value as? Int { return integer != 0 }
        return false
    }

    private static func string(_ dictionary: [String: Any], _ key: String) -> String? {
        dictionary[key] as? String
    }

    private static func dataValue(_ dictionary: [String: Any], _ key: String) -> Data? {
        guard let value = dictionary[key] else { return nil }
        if let data = value as? Data { return data }
        if let data = value as? NSData { return data as Data }
        return nil
    }
}
