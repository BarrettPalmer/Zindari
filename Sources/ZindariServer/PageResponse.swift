import ZindariModels
import ZindariUI

extension Response {
    /// A page as HTML, together with the data it shows. The application in the browser starts with the same data through
    /// `WebApplication.run(with:_:)` and continues with this page. Everything in `data` is visible to the user.
    ///
    /// Throws the first error that an effect of the page throws. The page needs the files of a web build at `/`.
    public init<Content: Model, Root: Component>(
        status: Status = .ok, title: String, language: String = "en", data: Content, page: (Content) -> Root
    ) throws {
        let html = try Self.render { $0.mount(page(data)) }
        self.init(status: status, title: title, language: language, data: data.json, html: html)
    }

    /// The page at `address`, for an application with several pages.
    public init<Content: Model, Root: Component>(
        status: Status = .ok, title: String, language: String = "en", at address: Address?, data: Content,
        page: (Computed<Address?>, InitialData<Content>) -> Root
    ) throws {
        let html = try Self.render { $0.mount(at: address) { page($0, InitialData(data)) } }
        self.init(status: status, title: title, language: language, data: data.json, html: html)
    }

    private init(status: Status, title: String, language: String, data: JSONValue, html: String) {
        // Inside a script element, `<` could end it. JSON contains the character only in texts, where it can be escaped.
        let json = String(decoding: data.bytes, as: UTF8.self).split(
            separator: "<", omittingEmptySubsequences: false
        )
        .joined(separator: "\\u003c")
        let document = """
            <!doctype html>
            <html lang="\(escapeHTML(language))"><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>\(escapeHTML(title))</title><link rel="icon" href="data:,">
            <link rel="stylesheet" href="/zindari.css"><script type="module" src="/zindari-runtime.js"></script></head>
            <body><main data-zindari-app="/app.wasm">\(html)</main>
            <script type="application/json" id="zindari-data">\(json)</script></body></html>
            """
        self.init(status: status, body: ResponseBody(Array(document.utf8)))
        headers["content-type"] = "text/html; charset=utf-8"
        headers["cache-control"] = "no-store"
        headers["x-content-type-options"] = "nosniff"
        headers["content-security-policy"] = """
            default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; style-src 'self'; connect-src 'self'; \
            img-src 'self' data:; base-uri 'none'; form-action 'none'; frame-ancestors 'none'
            """
    }

    private static func render(_ mount: (Mounter<HTMLHost>) -> Void) throws -> String {
        let host = HTMLHost()
        let mounter = Mounter(host: host)
        var failure: (any Error)?
        mounter.onError { error in failure = failure ?? error }
        mount(mounter)
        defer { mounter.unmount() }
        if let failure { throw failure }
        return host.html
    }
}
