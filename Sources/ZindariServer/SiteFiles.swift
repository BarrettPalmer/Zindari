import ZindariRouter

/// The files of a website, such as the output of `build-web.sh`. They are kept in memory, so a request can only reach files
/// that are listed here, whatever its path contains.
public struct SiteFiles: Sendable {
    private let responses: [Address: Response]

    /// `files` maps relative paths such as `app.wasm` to their content. `index.html` also answers `/`.
    public init(_ files: [String: [UInt8]] = [:]) {
        var responses: [Address: Response] = [:]
        for (path, bytes) in files {
            var response = Response(body: ResponseBody(bytes))
            response.headers["content-type"] = Self.contentType(of: path)
            response.headers["x-content-type-options"] = "nosniff"
            // Browsers may keep a copy, but ask before using it. Otherwise an old page could load a new application.
            response.headers["cache-control"] = "no-cache"
            responses[Address(segments: path.split(separator: "/").map(String.init))] = response
            if path == "index.html" { responses[Address(segments: [])] = response }
        }
        self.responses = responses
    }

    func response(at address: Address) -> Response? {
        responses[address]
    }

    private static func contentType(of path: String) -> String {
        switch path.split(separator: ".").last?.lowercased() {
        case "html": "text/html; charset=utf-8"
        case "css": "text/css; charset=utf-8"
        case "js": "text/javascript; charset=utf-8"
        case "json": "application/json"
        case "wasm": "application/wasm"
        case "txt": "text/plain; charset=utf-8"
        case "svg": "image/svg+xml"
        case "png": "image/png"
        case "jpg", "jpeg": "image/jpeg"
        case "webp": "image/webp"
        case "ico": "image/x-icon"
        case "woff2": "font/woff2"
        default: "application/octet-stream"
        }
    }
}
