import Foundation

enum Net {
    static let userAgent = "NovaPlayer/1.0 (iOS)"

    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 30
        c.timeoutIntervalForResource = 300
        c.httpAdditionalHeaders = ["User-Agent": userAgent]
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: c)
    }()

    static func data(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw AppError("Der Server antwortet mit HTTP \(http.statusCode)")
        }
        return data
    }

    static func text(_ urlString: String) async throws -> String {
        guard let url = URL(lenient: urlString) else { throw AppError("Die Adresse ist ungültig") }
        return String(decoding: try await data(url), as: UTF8.self)
    }
}
