import StarterShared
import ZindariServer

let handlers = [
    Handler(.get, Route("/")) { request in
        let greeting = Greeting(message: "Hello, rendered on the server")
        return try Response(title: "Starter", data: greeting) { StartPage(client: .inactive, greeting: $0) }
    },
    Handler(findGreeting) { _ in Greeting(message: "Hello from the endpoint") },
]
