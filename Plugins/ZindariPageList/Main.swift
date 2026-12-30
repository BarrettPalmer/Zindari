import Foundation

/// Usage: ZindariPageList <output> <page file> …
@main
struct Main {
    static func main() throws {
        let paths = CommandLine.arguments.dropFirst()
        guard let output = paths.first else {
            stop("error: ZindariPageList needs the path of its output")
        }
        let files = try paths.dropFirst().map { path in
            SourceFile(path: path, content: try String(contentsOfFile: path, encoding: .utf8))
        }
        do {
            try write(PageList(files).source, to: output)
        } catch let problems as PageProblems {
            stop(problems.list.map(\.description).joined(separator: "\n"))
        }
    }

    /// Leaves an equal file alone, so that a change inside a page does not compile the list again.
    private static func write(_ source: String, to path: String) throws {
        if let present = FileManager.default.contents(atPath: path), present == Data(source.utf8) { return }
        try source.write(toFile: path, atomically: true, encoding: .utf8)
    }

    private static func stop(_ message: String) -> Never {
        FileHandle.standardError.write(Data("\(message)\n".utf8))
        exit(1)
    }
}
