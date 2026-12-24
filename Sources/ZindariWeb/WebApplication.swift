@_exported import ZindariUI

#if os(WASI)
    import CZindariWebBridge

    /// Runs a Zindari component as the content of a web page.
    public enum WebApplication {
        // The browser calls into this module from one thread only; the module is built without threads.
        nonisolated(unsafe) fileprivate static var mounter: Mounter<WebHost>?
        // The same applies here. The browser sets it before `main` runs.
        nonisolated(unsafe) private static var address: Address?

        /// Mounts `root`. Call it once, from the application's `main`.
        public static func run<Root: Component>(_ root: Root) {
            makeMounter().mount(root)
        }

        /// Mounts an application with pages. `makeRoot` receives the address that the browser shows.
        public static func run<Root: Component>(_ makeRoot: (Computed<Address?>) -> Root) {
            makeMounter().mount(at: address, makeRoot)
        }

        fileprivate static func navigate(to destination: Address?) -> Bool {
            address = destination
            return mounter?.navigate(to: destination) ?? false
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
        return WebApplication.navigate(to: Address(parsing: path)) ? 1 : 0
    }
#endif
