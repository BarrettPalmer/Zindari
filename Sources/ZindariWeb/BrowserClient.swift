@_exported import ZindariNetworking

#if os(WASI)
    import CZindariWebBridge

    extension EndpointClient {
        /// Sends requests with the browser's `fetch`, to the website that the page came from.
        public static var browser: EndpointClient {
            BrowserRequests.deliver = BrowserRequests.finish(_:status:content:)
            return EndpointClient(send: BrowserRequests.start)
        }
    }

    enum BrowserRequests {
        // The browser calls into this module from one thread only; the module is built without threads.
        nonisolated(unsafe) private static var running: [UInt32: EndpointClient.Deliver] = [:]
        nonisolated(unsafe) private static var lastID: UInt32 = 0
        // Set only by applications that send requests, so the linker leaves the rest out of all others.
        nonisolated(unsafe) static var deliver: ((UInt32, UInt32, [UInt8]) -> Void)?

        fileprivate static func start(
            _ request: OutgoingRequest, deliver: @escaping EndpointClient.Deliver
        ) -> () -> Void {
            lastID += 1
            let id = lastID
            running[id] = deliver
            let head = Array("\(request.method.rawValue) \(request.path)".utf8)
            // JSON is never empty, so no bytes means no content.
            let content = request.content ?? []
            head.withUnsafeBufferPointer { head in
                content.withUnsafeBufferPointer { content in
                    zindari_host_request(
                        id, head.baseAddress, UInt32(head.count), content.baseAddress, UInt32(content.count))
                }
            }
            return {
                guard running.removeValue(forKey: id) != nil else { return }
                zindari_host_cancel(id)
            }
        }

        // Status 0 means that there was no response. The runtime adds 0x10000 to the status of a declared error.
        fileprivate static func finish(_ id: UInt32, status: UInt32, content: [UInt8]) {
            guard let deliver = running.removeValue(forKey: id) else { return }
            let response =
                status == 0
                ? nil
                : IncomingResponse(
                    status: Int(status & 0xFFFF), content: content, isDeclaredFailure: status > 0xFFFF)
            WebApplication.update { deliver(response) }
        }
    }

    /// Receives content that the bridge allocated and frees after this call. Status 0 means that there was no response.
    @c(zindari_swift_respond)
    public func respondFromBrowser(id: UInt32, status: UInt32, bytes: UnsafePointer<UInt8>, count: UInt32) {
        guard let deliver = BrowserRequests.deliver else { return }
        deliver(id, status, Array(UnsafeBufferPointer(start: bytes, count: Int(count))))
    }
#endif
