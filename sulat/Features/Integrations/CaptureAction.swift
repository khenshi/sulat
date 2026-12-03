import Foundation

/// Public capture requests contain no journal identity or content and confer no authorization.
enum CaptureAction: Equatable, Sendable {
    case write
    case emotion(Int?)
    static var scheme: String { Bundle.main.object(forInfoDictionaryKey: "SulatCaptureScheme") as? String ?? "sulat" }
    func url(scheme: String = Self.scheme) -> URL {
        var components = URLComponents()
        components.scheme = scheme; components.host = "capture"
        switch self {
        case .write: components.path = "/v1/write"
        case .emotion(let level):
            components.path = "/v1/emotion"
            if let level { components.queryItems = [URLQueryItem(name: "level", value: String(level))] }
        }
        return components.url!
    }
    static func parse(_ url: URL, scheme: String = Self.scheme) -> Self? {
        guard url.absoluteString.utf8.count <= 256,
              url.absoluteString.hasPrefix(scheme + "://capture/v1/"),
              let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              c.scheme == scheme, c.host == "capture", c.user == nil, c.password == nil,
              c.port == nil, c.fragment == nil, c.percentEncodedPath == c.path else { return nil }
        switch c.path {
        case "/v1/write": return c.query == nil ? .write : nil
        case "/v1/emotion":
            guard c.query != nil else { return .emotion(nil) }
            guard let items = c.queryItems, items.count == 1, items[0].name == "level",
                  let value = items[0].value, ["1", "2", "3", "4", "5"].contains(value), c.percentEncodedQuery == "level=" + value else { return nil }
            return .emotion(Int(value))
        default: return nil
        }
    }
}
