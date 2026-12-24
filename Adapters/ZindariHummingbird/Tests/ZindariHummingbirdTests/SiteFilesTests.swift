import Foundation
import Testing
import ZindariHummingbird
import ZindariServer

@Suite struct SiteFilesTests {
    @Test func servesOnlyTheVisibleFilesOfItsFolder() async throws {
        let parent = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = parent.appendingPathComponent("site")
        defer { #expect(throws: Never.self) { try FileManager.default.removeItem(at: parent) } }
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("images"), withIntermediateDirectories: true)
        try Data("secret".utf8).write(to: parent.appendingPathComponent("secret.txt"))
        for name in ["index.html", ".env", "images/a b.svg"] {
            try Data(name.utf8).write(to: folder.appendingPathComponent(name))
        }
        try FileManager.default.createSymbolicLink(
            at: folder.appendingPathComponent("link.txt"),
            withDestinationURL: parent.appendingPathComponent("secret.txt"))

        let application = ServerApplication(
            [], files: try SiteFiles(contentsOf: folder.path), onError: { _, _ in })
        func status(_ target: String) async -> Status {
            await application.respond(to: Request(.get, target)).status
        }
        for target in ["/", "/index.html", "/images/a%20b.svg"] { #expect(await status(target) == .ok) }
        for target in [
            "/.env", "/link.txt", "/images", "/../secret.txt", "/%2e%2e/secret.txt", "/..%2Fsecret.txt",
        ] {
            #expect(await status(target) == .notFound, "\(target)")
        }
    }

    @Test func aMissingFolderIsAnError() {
        #expect(throws: (any Error).self) { try SiteFiles(contentsOf: "/does/not/exist") }
    }
}
