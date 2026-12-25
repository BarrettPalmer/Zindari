import ZindariRouter
import ZindariServer

private struct Failure: Error {}

let application = ServerApplication(
    [
        Handler(.get, Route("/")) { _ in Response(text: "home é") },
        Handler(.get, Route("/orders/{name}", String.self)) { _, name in Response(text: "order \(name)") },
        Handler(.delete, Route("/orders/{name}", String.self)) { _, _ in Response(status: .noContent) },
        Handler(.post, Route("/echo")) { request in
            Response(status: .created, body: ResponseBody(try await request.body.collect(upTo: 100_000)))
        },
        Handler(.get, Route("/headers")) { request in
            var response = Response(
                text: request.headers.fields.map { "\($0.name)=\($0.value)" }.joined(separator: "\n"))
            response.headers.add("a=1", for: "set-cookie")
            response.headers.add("b=2", for: "set-cookie")
            response.headers["location"] = "/a\r\nx-injected: 1"
            return response
        },
        Handler(.get, Route("/stream")) { _ in
            Response(
                body: ResponseBody { send in
                    for number in 1...3 { try await send(Array("part \(number)\n".utf8)) }
                })
        },
        Handler(.get, Route("/interrupted")) { _ in
            Response(
                body: ResponseBody { send in
                    try await send(Array("begin".utf8))
                    throw Failure()
                })
        },
        Handler(.get, Route("/slow")) { _ in
            try await Task.sleep(for: .milliseconds(900))
            return Response(text: "finished")
        },
        Handler(.post, Route("/stuck")) { _ in
            try await Task.sleep(for: .seconds(600))
            return Response(text: "late")
        },
        Handler(.get, Route("/broken")) { _ in throw Failure() },
    ],
    timeLimit: .seconds(2), onError: { _, _ in })

func bytes(of response: Response) async throws -> [UInt8] {
    var bytes: [UInt8] = []
    try await response.body.write { bytes += $0 }
    return bytes
}
