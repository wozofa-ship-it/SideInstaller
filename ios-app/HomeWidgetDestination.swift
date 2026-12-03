import Foundation

enum HomeWidgetDestination: String, CaseIterable {
    case apps, files, downloads, sources

    var url: URL {
        // The scheme, host and enum values are fixed URL-safe strings.
        URL(string: "sideinstaller://open/\(rawValue)")!
    }

    init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == "sideinstaller", components.host == "open",
              components.user == nil, components.password == nil, components.port == nil,
              components.query == nil, components.fragment == nil,
              components.path.first == "/" else { return nil }
        self.init(rawValue: String(components.path.dropFirst()))
    }
}
