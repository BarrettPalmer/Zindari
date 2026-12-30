import ZindariModels
import ZindariWeb

/// Exercises behaviour that needs a real browser. Each section has its own state.
struct FixtureApp: Component {
    let address: Computed<Address?>

    func body(in scope: Scope) -> Element {
        CrashSection()
        ListSection()
        InputSection()
        ModelSection()
        LoadSection()
        FailureSection()
        PagesSection(address: address)
    }
}

private struct CrashSection: Component {
    func body(in scope: Scope) -> Element {
        let count = scope.signal(0)
        let numbers = [1, 2, 3]
        Text { "Crash count: \(count.value)" }
        Button("Count") { count.value += 1 }
        Button("Read past the end") { count.value = numbers[count.value + 3] }
        Button("Stop with fatalError") { fatalError("a message from the application") }
        Button("Write in a computed value") {
            let invalid = scope.computed {
                count.value += 1
                return count.peek()
            }
            count.value = invalid.value
        }
    }
}

private struct ListSection: Component {
    func body(in scope: Scope) -> Element {
        let order = scope.signal([1, 2, 3, 4])
        let isShown = scope.signal(true)
        Button("Reverse") { order.value.reverse() }
        Button("Move last to front") { order.value.insert(order.value.removeLast(), at: 0) }
        Button("Remove first") { order.value.removeFirst() }
        Button("Toggle list") { isShown.value.toggle() }
        Show(when: { isShown.value }) {
            ForEach({ order.value }, id: { $0 }) { NoteRow(number: $0) }
        } otherwise: {
            Text("The list is hidden")
        }
    }
}

private struct NoteRow: Component {
    let number: Computed<Int>

    func body(in scope: Scope) -> Element {
        let note = scope.signal("")
        TextField(text: note) { "Note \(number.value)" }
    }
}

private struct InputSection: Component {
    func body(in scope: Scope) -> Element {
        let name = scope.signal("Ada")
        let digits = scope.signal("")
        let _ = scope.effect { digits.value = digits.value.filter { "0"..."9" ~= $0 } }
        TextField("Name", text: name)
        Text { "Hello, \(name.value)!" }
        Button("Clear name") { name.value = "" }
        TextField("Digits", text: digits)
    }
}

private struct Note: ModelObject {
    let id: Int
    let text: String
    let weight: Double?
    let tags: [String]

    init(from object: JSONObject) throws(JSONError) {
        id = try object.read("id")
        text = try object.read("text")
        weight = try object.read("weight")
        tags = try object.read("tags")
    }

    func write(to object: inout JSONObject) {
        object.write(id, as: "id")
        object.write(text, as: "text")
        object.write(weight, as: "weight")
        object.write(tags, as: "tags")
    }
}

private struct ModelSection: Component {
    func body(in scope: Scope) -> Element {
        let source = scope.signal("")
        TextField("JSON", text: source)
        Text { "Model: \(describe(source.value))" }
    }

    private func describe(_ source: String) -> String {
        do {
            let note = try Note(json: JSONValue(parsing: source))
            return String(decoding: note.json.bytes, as: UTF8.self)
        } catch {
            switch error {
            case .invalidSyntax(let offset): return "invalid at \(offset)"
            case .tooDeep(let limit): return "deeper than \(limit)"
            case .missingField(let name): return "missing \(name)"
            case .wrongType(let name): return "wrong type for \(name)"
            }
        }
    }
}

@main
struct Main {
    static func main() {
        WebApplication.run { FixtureApp(address: $0) }
    }
}
