import Foundation
import HTTPTypes
import Hummingbird
import HummingbirdTesting
import NIOCore
import Testing
import ZindariServer

@testable import ZindariHummingbird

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
            await application.respond(to: ZindariServer.Request(.get, target)).status
        }
        for target in ["/", "/index.html", "/images/a%20b.svg"] { #expect(await status(target) == .ok) }
        for target in [
            "/.env", "/link.txt", "/images", "/../secret.txt", "/%2e%2e/secret.txt", "/..%2Fsecret.txt",
        ] {
            #expect(await status(target) == .notFound, "\(target)")
        }
    }

    /// The requests share a connection, so content after a 304 would spoil the next answer.
    @Test func compressedFilesAndCopiesTravelOverTheNetwork() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { #expect(throws: Never.self) { try FileManager.default.removeItem(at: folder) } }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let packed = Data([0x1f, 0x8b, 0, 1, 2])
        try Data("plain content".utf8).write(to: folder.appendingPathComponent("app.js"))
        try packed.write(to: folder.appendingPathComponent("app.js.gz"))
        let application = ServerApplication(
            [], files: try SiteFiles(contentsOf: folder.path), onError: { _, _ in })
        let server = application.makeHummingbirdApplication(host: "127.0.0.1", port: 0)

        try await server.test(.live) { client in
            let first = try await client.execute(
                uri: "/app.js", method: .get, headers: [.acceptEncoding: "br, gzip"])
            #expect(first.headers[.contentEncoding] == "gzip")
            #expect(first.headers[.vary] == "accept-encoding")
            #expect(Data(buffer: first.body) == packed)
            let tag = try #require(first.headers[.eTag])
            for method in [HTTPRequest.Method.get, .head] {
                let again = try await client.execute(
                    uri: "/app.js", method: method,
                    headers: [.acceptEncoding: "gzip", .ifNoneMatch: "W/\(tag)"])
                #expect(again.status == .notModified)
                #expect(again.headers[.eTag] == tag)
                #expect(again.headers[.contentLength] == nil)
                #expect(again.headers[.transferEncoding] == nil)
                #expect(again.body.readableBytes == 0)
            }
            let plain = try await client.execute(uri: "/app.js", method: .get, headers: [.ifNoneMatch: tag])
            #expect(plain.status == .ok)
            #expect(plain.headers[.contentEncoding] == nil)
            #expect(String(buffer: plain.body) == "plain content")
            let hidden = try await client.execute(uri: "/app.js.gz", method: .get)
            #expect(hidden.status == .notFound)
        }
    }

    @Test func aMissingFolderIsAnError() {
        #expect(throws: (any Error).self) { try SiteFiles(contentsOf: "/does/not/exist") }
    }
}
