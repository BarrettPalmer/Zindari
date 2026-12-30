import ZindariRouter

/// The files of a website, such as the output of `build-web.sh`. They are kept in memory, so a request can only reach files
/// that are listed here, whatever its path contains.
///
/// A file `name.gz` beside a file `name` is its compressed form. Browsers that accept gzip get it under the address of
/// `name`, and `name.gz` has no address of its own. Every file has an `etag`, so browsers only load changed files again.
public struct SiteFiles: Sendable {
    private let files: [Address: SiteFile]

    /// `files` maps relative paths such as `app.wasm` to their content. `index.html` also answers `/`.
    public init(_ files: [String: [UInt8]] = [:]) {
        var served: [Address: SiteFile] = [:]
        for (path, bytes) in files {
            if path.hasSuffix(".gz"), files[String(path.dropLast(3))] != nil { continue }
            var headers = Headers()
            headers["content-type"] = Self.contentType(of: path)
            headers["x-content-type-options"] = "nosniff"
            // Browsers may keep a copy, but ask before using it. Otherwise an old page could load a new application.
            headers["cache-control"] = "no-cache"
            headers["vary"] = "accept-encoding"
            let file = SiteFile(bytes, compressed: files[path + ".gz"], headers: headers)
            served[Address(segments: path.split(separator: "/").map(String.init))] = file
            if path == "index.html" { served[Address(segments: [])] = file }
        }
        self.files = served
    }

    func file(at address: Address) -> SiteFile? {
        files[address]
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
