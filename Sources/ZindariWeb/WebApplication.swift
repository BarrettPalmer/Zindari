@_exported import ZindariUI

#if os(WASI)
    import CZindariWebBridge

    /// Runs a Zindari component as the content of a web page.
    public enum WebApplication {
        // The browser calls into this module from one thread only; the module is built without threads.
        nonisolated(unsafe) fileprivate static var mounter: Mounter<WebHost>?

        /// Mounts `root`. Call it once, from the application's `main`.
        public static func run<Root: Component>(_ root: Root) {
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
            mounter.mount(root)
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
#endif
