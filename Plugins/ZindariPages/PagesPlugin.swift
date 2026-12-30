import Foundation
import PackagePlugin

/// Lists the pages in the `Pages` folder of a target, so that the application does not have to.
@main
struct PagesPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: any Target) throws -> [Command] {
        guard let target = target as? any SourceModuleTarget else { return [] }
        let folder = target.directoryURL.appendingPathComponent("Pages", isDirectory: true).path + "/"
        let files = target.sourceFiles(withSuffix: "swift").map(\.url)
            .filter { $0.path.hasPrefix(folder) }
            .sorted { $0.path < $1.path }
        guard !files.isEmpty else {
            Diagnostics.error(
                "\(target.name) uses the plugin ZindariPages, but has no Swift files in \(folder)")
            return []
        }
        let output = context.pluginWorkDirectoryURL.appendingPathComponent("DiscoveredPages.swift")
        return [
            .buildCommand(
                displayName: "Listing the pages of \(target.name)",
                executable: try context.tool(named: "ZindariPageList").url,
                arguments: [output.path] + files.map(\.path),
                inputFiles: files,
                outputFiles: [output])
        ]
    }
}
