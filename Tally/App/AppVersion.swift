import Foundation

/// Numeric dot-separated application version (e.g. `1.3.0`, `v1.10.0`).
/// Compares numerically (`1.10.0 > 1.9.0`) and treats trailing zero components as equal (`1.3 == 1.3.0`).
struct AppVersion: Comparable, Hashable, Codable, Sendable, CustomStringConvertible {
    /// Original normalized version string without a leading `v` (e.g. `"1.10.0"`).
    let string: String
    let components: [Int]

    var description: String { string }

    init?(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let body: Substring
        if trimmed.first == "v" || trimmed.first == "V" {
            body = trimmed.dropFirst()
        } else {
            body = trimmed[...]
        }
        guard !body.isEmpty else { return nil }
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2 && parts.count <= 4 else { return nil }

        var parsed: [Int] = []
        parsed.reserveCapacity(parts.count)
        for part in parts {
            guard !part.isEmpty, part.allSatisfy({ $0.isASCII && $0.isNumber }),
                  let number = Int(part), number >= 0 else {
                return nil
            }
            parsed.append(number)
        }
        self.string = String(body)
        self.components = parsed
    }

    private var normalizedComponents: [Int] {
        var trimmed = components
        while trimmed.count > 1 && trimmed.last == 0 {
            trimmed.removeLast()
        }
        return trimmed
    }

    static func == (lhs: AppVersion, rhs: AppVersion) -> Bool {
        lhs.normalizedComponents == rhs.normalizedComponents
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(normalizedComponents)
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let count = max(lhs.components.count, rhs.components.count)
        for index in 0..<count {
            let left = index < lhs.components.count ? lhs.components[index] : 0
            let right = index < rhs.components.count ? rhs.components[index] : 0
            if left != right { return left < right }
        }
        return false
    }
}

/// Validated Tally release resolved from GitHub's latest release redirect.
struct AppUpdateRelease: Equatable, Sendable {
    let version: AppVersion
    let tagName: String
    let releasePageURL: URL
    let dmgURL: URL
    let checksumURL: URL
    let dmgFileName: String
    let checksumFileName: String

    /// Builds a release and its canonical GitHub asset URLs from a validated version,
    /// matching `install.sh`.
    static func githubRelease(version: AppVersion) -> AppUpdateRelease {
        let tagName = "v\(version.string)"
        let dmgFileName = "Tally-\(version.string).dmg"
        let checksumFileName = "\(dmgFileName).sha256"
        let base = "https://\(AppUpdateConfiguration.repositoryHost)\(AppUpdateConfiguration.repositoryPath)/releases"
        return AppUpdateRelease(
            version: version,
            tagName: tagName,
            releasePageURL: URL(string: "\(base)/tag/\(tagName)")!,
            dmgURL: URL(string: "\(base)/download/\(tagName)/\(dmgFileName)")!,
            checksumURL: URL(string: "\(base)/download/\(tagName)/\(checksumFileName)")!,
            dmgFileName: dmgFileName,
            checksumFileName: checksumFileName
        )
    }

    /// Parses the SHA-256 hex digest from a `.sha256` file (`<hex>  Tally-<version>.dmg`).
    static func parseSHA256(_ text: String) -> String? {
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            guard let token = trimmed.split(whereSeparator: \.isWhitespace).first else { return nil }
            let digest = String(token).lowercased()
            guard digest.count == 64, digest.allSatisfy({ $0.isASCII && $0.isHexDigit }) else {
                return nil
            }
            return digest
        }
        return nil
    }
}

/// Validates the `Location` header returned by `https://github.com/minhtu2501/tally/releases/latest`.
enum GitHubReleaseRedirectParser {
    static func parse(location: String?) throws -> AppUpdateRelease {
        guard let raw = location?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let components = URLComponents(string: raw),
              let scheme = components.scheme?.lowercased() else {
            throw AppUpdateCheckError.invalidRedirect
        }

        guard scheme == "https" else {
            throw AppUpdateCheckError.insecureRedirect
        }

        guard let host = components.host?.lowercased(),
              host == AppUpdateConfiguration.repositoryHost,
              components.port == nil,
              components.user == nil,
              components.password == nil,
              components.query == nil,
              components.fragment == nil else {
            throw AppUpdateCheckError.invalidRedirect
        }

        let path = components.percentEncodedPath
        let releasesPath = "\(AppUpdateConfiguration.repositoryPath)/releases"
        if path == releasesPath || path == "\(releasesPath)/" {
            throw AppUpdateCheckError.noPublishedRelease
        }

        let tagPrefix = "\(releasesPath)/tag/"
        guard path.hasPrefix(tagPrefix) else {
            throw AppUpdateCheckError.invalidRedirect
        }

        let tag = String(path.dropFirst(tagPrefix.count))
        guard !tag.isEmpty, !tag.contains("/") else {
            throw AppUpdateCheckError.invalidRedirect
        }

        guard tag.hasPrefix("v") else {
            throw AppUpdateCheckError.invalidVersion(tag)
        }

        let rawVersion = String(tag.dropFirst())
        guard !rawVersion.hasPrefix("v"),
              !rawVersion.hasPrefix("V"),
              let version = AppVersion(rawVersion),
              version.string == rawVersion else {
            throw AppUpdateCheckError.invalidVersion(tag)
        }

        return AppUpdateRelease.githubRelease(version: version)
    }
}
