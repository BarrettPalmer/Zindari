import ZindariWeb

public struct RowsApp: Component {
    private let count: Int

    public init(count: Int) {
        self.count = count
    }

    public func body(in scope: Scope) -> Element {
        let rows = (0..<count).map { _ in scope.signal(0) }
        Button("Update one") { rows[rows.count / 2].value += 1 }
        Button("Update all") { for row in rows { row.value += 1 } }
        VStack {
            for (index, row) in rows.enumerated() {
                Text { "Row \(index): \(row.value)" }
            }
        }
    }
}
