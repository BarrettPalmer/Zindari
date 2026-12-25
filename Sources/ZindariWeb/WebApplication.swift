@_exported import ZindariUI

#if os(WASI)
    import CZindariWebBridge

    /// Runs a Zindari component as the content of a web page.
    public enum WebApplication {
        // The browser calls into this module from one thread only; the module is built without threads.
        nonisolated(unsafe) fileprivate static var mounter: Mounter<WebHost>?
        // The same applies to both. The browser sets the path before `main` runs. Only applications with pages set
        // `showPath`, so the linker leaves the code that reads addresses out of all others.
        nonisolated(unsafe) private static var path = ""
        nonisolated(unsafe) private static var showPath: ((String) -> Bool)?

        /// Mounts `root`. Call it once, from the application's `main`.
        public static func run<Root: Component>(_ root: Root) {
            makeMounter().mount(root)
        }

        /// Mounts an application with pages. `makeRoot` receives the address that the browser shows.
        public static func run<Root: Component>(_ makeRoot: (Computed<Address?>) -> Root) {
            let mounter = makeMounter()
            showPath = { mounter.navigate(to: Address(parsing: $0)) }
            mounter.mount(at: Address(parsing: path), makeRoot)
        }

        /// Takes over a page that the server rendered with `Response(title:data:page:)`. Both sides must create the same
        /// page from the same data; otherwise the page is repaired, which the user may see.
        public static func run<Content: Model, Root: Component>(
            with content: Content.Type, _ makeRoot: (Content) -> Root
        ) {
            makeMounter().mount(makeRoot(readData()))
        }

        /// Takes over a page of an application with several pages.
        public static func run<Content: Model, Root: Component>(
            with content: Content.Type, _ makeRoot: (Computed<Address?>, InitialData<Content>) -> Root
        ) {
            run { makeRoot($0, InitialData(readData())) }
        }

        private static func readData<Content: Model>() -> Content {
            let size = Int(zindari_host_data_size())
            let bytes = [UInt8](unsafeUninitializedCapacity: size) { buffer, count in
                // The browser writes exactly `size` bytes, the capacity of this buffer.
                if size > 0, let address = buffer.baseAddress { zindari_host_copy_data(address) }
                count = size
            }
            do {
                return try Content(json: JSONValue(parsing: bytes))
            } catch {
                report("the page came without the data that the application needs")
                fatalError("Zindari: the page came without the data that the application needs")
            }
        }

        fileprivate static func navigate(to path: String) -> Bool {
            self.path = path
            return showPath?(path) ?? false
        }

        static func update(_ change: () -> Void) {
            mounter?.update(change)
        }

        private static func makeMounter() -> Mounter<WebHost> {
            let runtime = ReactiveRuntime()
            runtime.onFailure = report
            guard mounter == nil else { runtime.fail("WebApplication.run was called twice") }
            let host = WebHost { bytes in
                bytes.withUnsafeBufferPointer { buffer in
                    guard let address = buffer.baseAddress else { return }
                    zindari_host_commit(address, UInt32(buffer.count))
                }
            }
            let mounter = Mounter(host: host, runtime: runtime)
            self.mounter = mounter
            return mounter
        }

        private static func report(_ message: String) {
            let bytes = Array(message.utf8)
            bytes.withUnsafeBufferPointer { buffer in
                guard let address = buffer.baseAddress else { return }
                zindari_host_report(address, UInt32(buffer.count))
            }
        }
    }

    @c(zindari_swift_dispatch)
    public func dispatchFromBrowser(node: UInt32, event: UInt8) {
        guard let event = EventKind(rawValue: event) else { return }
        WebApplication.mounter?.dispatch(event, to: NodeID(rawValue: node))
    }

    /// Receives text that the bridge allocated and frees after this call.
    @c(zindari_swift_input)
    public func inputFromBrowser(node: UInt32, bytes: UnsafePointer<UInt8>, count: UInt32) {
        let text = String(decoding: UnsafeBufferPointer(start: bytes, count: Int(count)), as: UTF8.self)
        WebApplication.mounter?.dispatchInput(text, to: NodeID(rawValue: node))
    }

    /// Receives a path that the bridge allocated and frees after this call. Returns 1 if the application shows it.
    @c(zindari_swift_navigate)
    public func navigateFromBrowser(bytes: UnsafePointer<UInt8>, count: UInt32) -> UInt32 {
        let path = String(decoding: UnsafeBufferPointer(start: bytes, count: Int(count)), as: UTF8.self)
        return WebApplication.navigate(to: path) ? 1 : 0
    }
#endif
