import Foundation
public import ZindariServer

extension SiteFiles {
    /// Reads every file in a folder into memory. Leaves out hidden files and symbolic links, which could lead elsewhere.
    public init(contentsOf folder: String) throws {
        let root = URL(fileURLWithPath: folder, isDirectory: true)
        var files: [String: [UInt8]] = [:]
        for path in try FileManager.default.subpathsOfDirectory(atPath: root.path) {
            guard !path.split(separator: "/").contains(where: { $0.first == "." }) else { continue }
            let file = root.appendingPathComponent(path)
            let type =
                try FileManager.default.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType
            if type == .typeRegular { files[path] = [UInt8](try Data(contentsOf: file)) }
        }
        self.init(files)
    }
}
