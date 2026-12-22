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
        try await send(request, in: session)
    }

    static func send(_ request: URLRequest, in session: URLSession) async throws -> (Data, URLResponse) {
        try await session.data(for: request, delegate: SameHostRedirects())
    }

    /// What `transport` answers to a request. An answer that is not from the same host over HTTPS is an
    /// error, whatever it says.
    static func answer(
        to request: URLRequest, through transport: @Sendable (URLRequest) async throws -> (Data, URLResponse)
    ) async throws -> (Data, URLResponse) {
        let (data, response) = try await transport(request)
        guard stays(at: request.url, response.url) else { throw UnexpectedHost() }
        return (data, response)
    }

    private static func stays(at requested: URL?, _ url: URL?) -> Bool {
        guard let url, let host = url.host()?.lowercased() else { return false }
        return url.scheme?.lowercased() == "https" && host == requested?.host()?.lowercased()
    }

    /// Follows a redirect only to the same host over HTTPS. Any other is never requested, and the redirect
    /// itself becomes the answer, which is a failure like any other status.
    private final class SameHostRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? {
            stays(at: task.originalRequest?.url, request.url) ? request : nil
        }
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()
}

struct UnexpectedHost: LocalizedError {
    var errorDescription: String? { "The price source answered from another address." }
}

/// Spaces out requests to a rate-limited source: one per interval after a success, and an
/// exponentially longer wait after each failure. Persisted, so a relaunch does not reset the wait.
struct RefreshSchedule: Codable, Equatable, Sendable {
    static let interval: TimeInterval = 5 * 60
    private static let longestBackoff: TimeInterval = 60 * 60
    /// The longest wait, even when the source asks for more. It bounds what a wrong header, or a Mac clock
    /// that was moved back, can do.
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
    /// Seconds to wait from a `Retry-After` header, when the source sent one.
    let retryAfter: TimeInterval?

    var errorDescription: String? {
        status == 429 ? "The price source is limiting requests." : "The price source answered with status \(status)."
    }

    static func check(_ response: URLResponse, now: Date) throws {
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else {
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap { seconds(in: $0, now: now) }
            throw HTTPFailure(status: http.statusCode, retryAfter: retryAfter.flatMap { $0.isFinite && $0 > 0 ? $0 : nil })
        }
    }

    /// The header is a number of seconds or a date, as `1800` or `Mon, 21 Dec 2026 08:30:00 GMT`. Only this
    /// modern form of the date is read; HTTP's two obsolete ones give the usual wait after a failure.
    private static func seconds(in header: String, now: Date) -> TimeInterval? {
        if let seconds = TimeInterval(header) { return seconds }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .gmt
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return formatter.date(from: header)?.timeIntervalSince(now)
    }
}
