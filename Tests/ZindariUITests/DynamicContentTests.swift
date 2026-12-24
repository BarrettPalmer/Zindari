import Testing
import ZindariUI

private struct Item: Equatable {
    let id: Int
    var title: String
}

private struct RepeatableGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 31)
    }
}

private final class LifetimeProbe {}

private struct Row: Component {
    let item: Computed<Item>
    let onBody: () -> Void

    func body(in scope: Scope) -> Element {
        let presses = scope.signal(0)
        let _ = onBody()
        Button {
            presses.value += 1
        } label: {
            presses.value == 0 ? item.value.title : "\(item.value.title) pressed \(presses.value)"
        }
    }
}

/// Mounts content whose signals share the mounter's runtime.
private struct Page {
    let host = TreeHost()
    let state = Scope()
    let mounter: Mounter<TreeHost>

    init() {
        mounter = Mounter(host: host, runtime: state.runtime)
    }

    func press(_ line: String) throws {
        mounter.dispatch(.press, to: try #require(host.node(showing: line)))
    }
}

@Suite struct ShowTests {
    private let page = Page()

    @Test func contentAppearsInPlaceAndDisappears() {
        let isShown = page.state.signal(false)
        page.mounter.mount(
            Content {
                Text("before")
                Show(when: { isShown.value }) { Text("content") }
                Text("after")
            }
        )
        #expect(page.host.lines() == ["before", "after"])
        isShown.value = true
        #expect(page.host.lines() == ["before", "content", "after"])
        isShown.value = false
        #expect(page.host.lines() == ["before", "after"])
    }

    @Test func alternativeReplacesContent() {
        let count = page.state.signal(0)
        page.mounter.mount(
            Content {
                Show(when: { count.value > 0 }) {
                    Text { "\(count.value) items" }
                } otherwise: {
                    Text("nothing")
                }
            }
        )
        #expect(page.host.lines() == ["nothing"])
        count.value = 1
        #expect(page.host.lines() == ["1 items"])
        page.host.resetCounts()
        count.value = 2
        #expect(page.host.lines() == ["2 items"])
        #expect(page.host.created == 0, "An unchanged condition must not recreate content")
    }

    @Test func removedContentLosesItsStateAndMemory() throws {
        let isShown = page.state.signal(true)
        weak var probe: LifetimeProbe?
        page.mounter.mount(
            Content {
                Show(when: { isShown.value }) {
                    Counter(object: {
                        let object = LifetimeProbe()
                        probe = object
                        return object
                    })
                }
            }
        )
        try page.press("0")
        #expect(page.host.lines() == ["1"])
        #expect(probe != nil)
        isShown.value = false
        #expect(probe == nil)
        isShown.value = true
        #expect(page.host.lines() == ["0"])
    }

    @Test func nestedContentKeepsItsPlace() {
        let outer = page.state.signal(false)
        let inner = page.state.signal(true)
        page.mounter.mount(
            Content {
                Show(when: { outer.value }) {
                    Show(when: { inner.value }) { Text("inner") }
                    Text("outer")
                }
                Text("last")
            }
        )
        outer.value = true
        #expect(page.host.lines() == ["inner", "outer", "last"])
        inner.value = false
        #expect(page.host.lines() == ["outer", "last"])
        inner.value = true
        #expect(page.host.lines() == ["inner", "outer", "last"])
        page.state.runtime.batch {
            outer.value = false
            inner.value = false
        }
        #expect(page.host.lines() == ["last"])
        page.mounter.unmount()
        #expect(page.host.children == [.root: []])
    }

    private struct Counter: Component {
        let object: () -> LifetimeProbe

        func body(in scope: Scope) -> Element {
            let count = scope.signal(0)
            let held = object()
            Button {
                withExtendedLifetime(held) { count.value += 1 }
            } label: {
                "\(count.value)"
            }
        }
    }
}

@Suite struct ForEachTests {
    private let page = Page()
    private let items: Signal<[Item]>

    init() {
        items = page.state.signal((1...4).map { Item(id: $0, title: "row \($0)") })
    }

    private func mountList(onBody: @escaping () -> Void = {}) {
        page.mounter.mount(
            Content { [items] in
                Text("start")
                ForEach({ items.value }, id: { $0.id }) { Row(item: $0, onBody: onBody) }
                Text("end")
            }
        )
        page.host.resetCounts()
    }

    private var rows: [String] { Array(page.host.lines().dropFirst().dropLast()) }

    @Test func changedItemUpdatesOnlyItsRow() {
        var bodyRuns = 0
        mountList { bodyRuns += 1 }
        items.value[1].title = "changed"
        #expect(rows == ["row 1", "changed", "row 3", "row 4"])
        #expect(bodyRuns == 4)
        #expect(page.host.created == 0)
        #expect(page.host.inserted == 0)
    }

    @Test func rowsKeepTheirStateWhenTheyMove() throws {
        mountList()
        try page.press("row 4")
        page.state.runtime.batch { items.value.insert(items.value.removeLast(), at: 0) }
        #expect(rows == ["row 4 pressed 1", "row 1", "row 2", "row 3"])
        #expect(page.host.created == 0)
        #expect(page.host.inserted == 1, "Only the row that moved may be touched")
    }

    @Test func addingAndRemovingTouchesOnlyThoseRows() {
        mountList()
        items.value.insert(Item(id: 9, title: "new"), at: 2)
        #expect(rows == ["row 1", "row 2", "new", "row 3", "row 4"])
        #expect(page.host.created == 1)
        page.host.resetCounts()
        items.value.removeAll { $0.id == 1 || $0.id == 4 }
        #expect(rows == ["row 2", "new", "row 3"])
        #expect(page.host.created == 0)
        #expect(page.host.inserted == 0)
    }

    @Test func removedRowIgnoresLateEventsAndReturnsFresh() throws {
        mountList()
        try page.press("row 2")
        let node = try #require(page.host.node(showing: "row 2 pressed 1"))
        let removed = items.value.remove(at: 1)
        page.mounter.dispatch(.press, to: node)
        #expect(rows == ["row 1", "row 3", "row 4"])
        items.value.append(removed)
        #expect(rows == ["row 1", "row 3", "row 4", "row 2"])
    }

    @Test func rowsWithSeveralNodesAndNestedContentMoveTogether() {
        let showsDetail = page.state.signal(true)
        page.mounter.mount(
            Content { [items] in
                ForEach({ items.value }, id: { $0.id }) { item in
                    Show(when: { showsDetail.value }) { Text { "detail \(item.value.id)" } }
                    Text { item.value.title }
                }
            }
        )
        items.value = [items.value[2], items.value[0]]
        #expect(page.host.lines() == ["detail 3", "row 3", "detail 1", "row 1"])
        showsDetail.value = false
        items.value.reverse()
        #expect(page.host.lines() == ["row 1", "row 3"])
        showsDetail.value = true
        #expect(page.host.lines() == ["detail 1", "row 1", "detail 3", "row 3"])
    }

    @Test func randomChangesMatchTheList() {
        var generator = RepeatableGenerator(state: 42)
        mountList()
        for step in 0..<500 {
            var next = items.value.filter { _ in Int.random(in: 0..<4, using: &generator) > 0 }
            for offset in 0..<Int.random(in: 0..<4, using: &generator) {
                let id = step * 10 + offset + 100
                next.insert(
                    Item(id: id, title: "row \(id)"),
                    at: Int.random(in: 0...next.count, using: &generator)
                )
            }
            if step % 3 == 0 { next.shuffle(using: &generator) }
            items.value = next
            #expect(rows == next.map(\.title))
            #expect(page.host.children.count == next.count + 4, "Removed nodes must be released")
        }
    }

    @Test func repeatedIdentifierReportsAndTraps() async {
        await #expect(processExitsWith: .failure) {
            let state = Scope()
            let mounter = Mounter(host: TreeHost(), runtime: state.runtime)
            mounter.mount(Content { ForEach({ [1, 1] }, id: { $0 }) { item in Text { "\(item.value)" } } })
        }
    }
}

@Suite struct TextFieldTests {
    private let page = Page()

    private func mountField(_ text: Signal<String>) throws -> NodeID {
        page.mounter.mount(
            Content {
                TextField("Name", text: text)
                Text { "Hello, \(text.value)!" }
            }
        )
        return try #require(page.host.node(showing: text.value))
    }

    @Test func typingUpdatesTheSignalAndItsReaders() throws {
        let name = page.state.signal("Ada")
        let field = try mountField(name)
        page.mounter.dispatchInput("Grace 🎉", to: field)
        #expect(name.value == "Grace 🎉")
        #expect(page.host.lines() == ["Grace 🎉", "Hello, Grace 🎉!"])
    }

    @Test func changingTheSignalUpdatesTheField() throws {
        let name = page.state.signal("Ada")
        _ = try mountField(name)
        name.value = ""
        #expect(page.host.lines() == ["", "Hello, !"])
    }

    @Test func rejectedInputIsWrittenBackToTheField() throws {
        let digits = page.state.signal("1")
        let field = try mountField(digits)
        page.state.effect { digits.value = digits.value.filter(\.isNumber) }
        page.host.setText("1a", of: field)
        page.mounter.dispatchInput("1a", to: field)
        #expect(page.host.text[field] == "1")
    }
}
