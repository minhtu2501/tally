import Foundation

/// Requests to public price sources. They carry nothing about the user: no cookies, no language,
/// and a User-Agent that names neither the Mac nor the macOS version, which URLSession adds by default.
enum PriceRequest {
    static func make(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpShouldHandleCookies = false
        request.setValue("CurrencyClient/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    static func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()
}

/// Spaces out requests to a rate-limited source: one per interval after a success, and an
/// exponentially longer wait after each failure. Persisted, so a relaunch does not reset the wait.
struct RefreshSchedule: Codable, Equatable, Sendable {
    static let interval: TimeInterval = 5 * 60
    private static let longestBackoff: TimeInterval = 60 * 60
    private static let longestWait: TimeInterval = 24 * 60 * 60

    private(set) var nextAttempt: Date?
    private(set) var failures = 0

    func allowsAttempt(at now: Date) -> Bool {
        guard let nextAttempt else { return true }
        // A date beyond the longest wait means the Mac's clock was moved back.
        return now >= nextAttempt || nextAttempt.timeIntervalSince(now) > Self.longestWait
    }

    /// Reserves the slot before the request is sent, so overlapping callers cannot send another.
    mutating func begin(at now: Date) {
        nextAttempt = now.addingTimeInterval(Self.interval)
    }

    mutating func succeed() {
        failures = 0
    }

    mutating func fail(at now: Date, retryAfter: TimeInterval? = nil) {
        failures = min(failures + 1, 10)
        let backoff = min(Self.interval * pow(2, Double(failures)), Self.longestBackoff)
        nextAttempt = now.addingTimeInterval(min(max(backoff, retryAfter ?? 0), Self.longestWait))
    }
}

struct HTTPFailure: LocalizedError {
    let status: Int
    /// Seconds from a `Retry-After` header, when the source sent one.
    let retryAfter: TimeInterval?

    var errorDescription: String? {
        status == 429 ? "The price source is limiting requests." : "The price source answered with status \(status)."
    }

    static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else {
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init)
            throw HTTPFailure(status: http.statusCode, retryAfter: retryAfter.flatMap { $0.isFinite && $0 > 0 ? $0 : nil })
        }
    }
}
