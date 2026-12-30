import ZindariRouter

/// Described once for both sides: the server answers it and the browser asks it.
public let findGreeting = Endpoint(.get, Route("/api/greeting"), response: Greeting.self)

public struct Greeting: ModelObject, Sendable {
    public let message: String

    public init(message: String) {
        self.message = message
    }

    public init(from object: JSONObject) throws(JSONError) {
        message = try object.read("message")
    }

    public func write(to object: inout JSONObject) {
        object.write(message, as: "message")
    }
}
