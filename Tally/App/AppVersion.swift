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

/// Validated Tally release parsed from GitHub's latest release response.
struct AppUpdateRelease: Equatable, Sendable {
    let version: AppVersion
    let tagName: String
    let releasePageURL: URL
    let dmgURL: URL
    let checksumURL: URL
    let dmgFileName: String
    let checksumFileName: String
}

enum AppUpdatePayloadError: LocalizedError, Equatable, Sendable {
    case invalidJSON
    case draftRelease
    case prerelease
    case invalidVersion(String)
    case invalidReleasePageURL
    case missingDMGAsset(expectedName: String)
    case missingChecksumAsset(expectedName: String)
    case insecureAssetURL

    var errorDescription: String? {
        switch self {
        case .invalidJSON:
            "GitHub returned an unexpected release response."
        case .draftRelease:
            "The latest GitHub entry is an unpublished draft."
        case .prerelease:
            "Only prerelease builds are currently published."
        case .invalidVersion(let tag):
            "Couldn’t read the release version from “\(tag)”."
        case .invalidReleasePageURL:
            "The release page URL from GitHub isn’t valid."
        case .missingDMGAsset(let expectedName):
            "The release doesn’t include \(expectedName)."
        case .missingChecksumAsset(let expectedName):
            "The release doesn’t include \(expectedName)."
        case .insecureAssetURL:
            "The release download URL must use HTTPS."
        }
    }
}

enum ReleasePayloadParser {
    private struct GitHubReleaseDTO: Decodable {
        struct AssetDTO: Decodable {
            let name: String
            let browserDownloadURL: String

            private enum CodingKeys: String, CodingKey {
                case name
                case browserDownloadURL = "browser_download_url"
            }
        }

        let tagName: String
        let htmlURL: String
        let draft: Bool
        let prerelease: Bool
        let assets: [AssetDTO]

        private enum CodingKeys: String, CodingKey {
            case tagName = "tag_name"
            case htmlURL = "html_url"
            case draft
            case prerelease
            case assets
        }
    }

    static func parse(_ data: Data) throws -> AppUpdateRelease {
        let dto: GitHubReleaseDTO
        do {
            dto = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
        } catch {
            throw AppUpdatePayloadError.invalidJSON
        }

        if dto.draft { throw AppUpdatePayloadError.draftRelease }
        if dto.prerelease { throw AppUpdatePayloadError.prerelease }

        guard let version = AppVersion(dto.tagName) else {
            throw AppUpdatePayloadError.invalidVersion(dto.tagName)
        }

        guard let releasePageURL = httpsURL(dto.htmlURL) else {
            throw AppUpdatePayloadError.invalidReleasePageURL
        }

        let expectedDMGName = "Tally-\(version.string).dmg"
        let expectedChecksumName = "\(expectedDMGName).sha256"

        guard let dmgAsset = dto.assets.first(where: { $0.name == expectedDMGName }) else {
            throw AppUpdatePayloadError.missingDMGAsset(expectedName: expectedDMGName)
        }
        guard let checksumAsset = dto.assets.first(where: { $0.name == expectedChecksumName }) else {
            throw AppUpdatePayloadError.missingChecksumAsset(expectedName: expectedChecksumName)
        }

        guard let dmgURL = httpsURL(dmgAsset.browserDownloadURL),
              let checksumURL = httpsURL(checksumAsset.browserDownloadURL) else {
            throw AppUpdatePayloadError.insecureAssetURL
        }

        return AppUpdateRelease(
            version: version,
            tagName: dto.tagName,
            releasePageURL: releasePageURL,
            dmgURL: dmgURL,
            checksumURL: checksumURL,
            dmgFileName: expectedDMGName,
            checksumFileName: expectedChecksumName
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

    private static func httpsURL(_ string: String) -> URL? {
        guard let url = URL(string: string),
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            return nil
        }
        return url
    }
}
