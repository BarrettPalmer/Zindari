import Testing
import ZindariServer
import ZindariUI

private struct Failure: Error {}

private struct Content: Component {
    let makeBody: (Scope) -> Element

    init(@ElementBuilder _ makeBody: @escaping (Scope) -> Element) { self.makeBody = makeBody }

    func body(in scope: Scope) -> Element { return makeBody(scope) }
}

private func html(of response: Response) async throws -> String {
    String(decoding: try await content(of: response), as: UTF8.self)
}

/// Only the application's part of the page.
private func render(@ElementBuilder _ makeBody: @escaping (Scope) -> Element) async throws -> String {
    let page = try await html(of: Response(title: "", data: Nothing()) { _ in Content(makeBody) })
    let start = try #require(page.firstRange(of: "app.wasm\">")).upperBound
    return String(page[start..<(try #require(page.firstRange(of: "</main>")).lowerBound)])
}

@Suite struct PageResponseTests {
    @Test func everyKindOfNodeHasItsHTML() async throws {
        let output = try await render { scope in
            Heading("Title", level: .two)
            VStack { HStack { Text { "Text" } } }
            TextField("Name", text: scope.signal("Ada"))
            Button("Press") {}
            Link("Open", to: Route("/a/{b}", String.self).address("c&d"))
        }
        #expect(
            output == """
                <h2 data-z="1">Title</h2>\
                <div class="zindari-vstack" data-z="2"><div class="zindari-hstack" data-z="3"><p data-z="4">Text</p></div></div>\
                <input type="text" data-z="5" aria-label="Name" placeholder="Name" value="Ada">\
                <button type="button" data-z="6">Press</button><a data-z="7" href="/a/c%26d">Open</a>
                """)
    }

    @Test func dynamicContentKeepsItsOrder() async throws {
        let output = try await render { scope in
            let rows = scope.signal([1, 2])
            ForEach({ rows.value }, id: { $0 }) { row in Text { "\(row.value)" } }
            // Changes made by effects belong to the page as well.
            let _ = scope.effect { if rows.value == [1, 2] { rows.value = [3, 2] } }
            Text("End")
        }
        let texts = output.split(separator: "<").compactMap { $0.split(separator: ">").dropFirst().first }
        #expect(texts == ["3", "2", "End"])
    }

    @Test func dataCannotBecomeMarkup() async throws {
        let hostile = "</script></main><img src=x onerror=alert(1)><!-- \"quoted\" & \r"
        let response = try Response(title: hostile, language: "\"><img>", data: hostile) { text in
            Content { scope in
                Heading(text)
                Button(text) {}
                TextField(text, text: scope.signal(text))
            }
        }
        let page = try await html(of: response)
        #expect(!page.contains("<img") && !page.contains("<!--"))
        #expect(page.components(of: "</script>") == 2 && page.components(of: "</main>") == 1)
        #expect(page.contains(#""\u003c/script>\u003c/main>\u003cimg src=x onerror=alert(1)>"#))
        #expect(page.contains("&quot;quoted&quot; &amp; &#13;"))
    }

    @Test func pagesAreNotStoredAndCannotBeFramed() throws {
        let response = try Response(status: .notFound, title: "", data: Nothing()) { _ in Text("") }
        #expect(response.status == .notFound)
        #expect(response.headers["content-type"] == "text/html; charset=utf-8")
        #expect(response.headers["cache-control"] == "no-store")
        #expect(response.headers["content-security-policy"]?.contains("frame-ancestors 'none'") == true)
    }

    @Test func theAddressSelectsThePageAndDataIsGivenOnce() async throws {
        let page = Route("/{name}", String.self)
        let response = try Response(title: "", at: page.address("here"), data: "data") { address, start in
            Pages(
                at: address, [Page(page) { Text("\($0) \(start.take() ?? "-") \(start.take() ?? "none")") }]
            ) { Text("") }
        }
        #expect(try await html(of: response).contains(">here data none</p>"))
    }

    @Test func anErrorInAnEffectFailsTheResponse() {
        #expect(throws: Failure.self) {
            try Response(title: "", data: Nothing()) { _ in
                Content { scope in
                    let _ = scope.effect { throw Failure() }
                    Text("")
                }
            }
        }
    }

    @Test func pagesRenderAtTheSameTime() async throws {
        let outputs = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<200 { group.addTask { try await renderRows() } }
            return try await group.reduce(into: Set<String>()) { $0.insert($1) }
        }
        #expect(outputs.count == 1)
    }

    private func renderRows() async throws -> String {
        try await render { _ in
            ForEach({ Array(0..<50) }, id: { $0 }) { row in Text { "\(row.value)" } }
        }
    }
}

extension String {
    fileprivate func components(of part: String) -> Int { ranges(of: part).count }
}
