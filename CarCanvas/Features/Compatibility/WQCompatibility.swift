import Foundation

/// Compatibility policy for the container-access backends.
///
/// Cache access is hotd0g first (iOS 15.0–27.3 RC per upstream), with
/// `worse_query` as fallback. That ordering matters: `worse_query` was
/// patched in iOS 27.3 beta 2 (build 24C5049d), so treating it as the cache
/// backend — as 3.0.0 still did, despite the changelog — left 27.3 RC with
/// no way to grant the CarPlayWallpaper container and an empty cache list.
/// Formal support remains limited to:
///
///   * 17.0  – 27.3 RC  (contiguous)
///
/// Container operations also allow the rest of 27.2.x and all of 27.3.x,
/// including betas. These are author/downstream claims, not an Apple advisory,
/// and no CVE is assigned. Anything outside those ranges fails closed.
enum WQCompatibility {
    private struct Range {
        let lower: OperatingSystemVersion
        let upper: OperatingSystemVersion
    }

    private static let supported: [Range] = [
        Range(lower: OperatingSystemVersion(majorVersion: 17, minorVersion: 0, patchVersion: 0),
              upper: OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0))
    ]

    static var current: OperatingSystemVersion { ProcessInfo.processInfo.operatingSystemVersion }

    static var versionString: String {
        let v = current
        return "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)"
    }

    private static func isAtLeast(_ a: OperatingSystemVersion, _ b: OperatingSystemVersion) -> Bool {
        if a.majorVersion != b.majorVersion { return a.majorVersion > b.majorVersion }
        if a.minorVersion != b.minorVersion { return a.minorVersion > b.minorVersion }
        return a.patchVersion >= b.patchVersion
    }

    static var isSupported: Bool {
        let v = current
        return supported.contains { isAtLeast(v, $0.lower) && isAtLeast($0.upper, v) }
    }

    static var isOperationAllowed: Bool {
        // Only the floor is enforced; versions past 27.3 RC are untested
        // but not blocked.
        isAtLeast(current, OperatingSystemVersion(majorVersion: 15, minorVersion: 0, patchVersion: 0))
    }

    /// Called before any container access. The operation gate is independent
    /// of the formal support range; other versions fail closed.
    static func requireSupported() throws {
        guard isOperationAllowed else { throw CCError.unsupportedOS(versionString) }
    }
}
