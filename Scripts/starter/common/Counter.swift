import ZindariUI

/// A number and the button that raises it.
public struct Counter: Component {
    public init() {}

    public func body(in scope: Scope) -> Element {
        let count = scope.signal(0)

        VStack {
            Text { "Pressed: \(count.value)" }
            Button("Press") { count.value += 1 }
        }
    }
}
