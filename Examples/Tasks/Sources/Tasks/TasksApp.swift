import ZindariWeb

struct TaskItem: Equatable {
    let id: Int
    let title: String
    var isDone = false
}

struct TasksApp: Component {
    private let titles = ["Write the engine", "Render in a browser", "<b>Escape</b> & display 🎉"]

    func body(in scope: Scope) -> Element {
        let tasks = scope.signal(titles.enumerated().map { TaskItem(id: $0.offset, title: $0.element) })
        let remaining = scope.computed { tasks.value.filter { !$0.isDone }.count }
        let visits = scope.signal(0)

        VStack {
            Heading("Tasks")
            Text { "\(remaining.value) of \(tasks.value.count) remaining" }
            NewTask(tasks: tasks)
            Show(when: { !tasks.value.isEmpty }) {
                ForEach({ tasks.value }, id: { $0.id }) { TaskRow(task: $0, tasks: tasks) }
            } otherwise: {
                Text("Nothing to do")
            }
            Text { "Unrelated counter: \(visits.value)" }
            Button("Count") { visits.value += 1 }
        }
    }
}

struct NewTask: Component {
    let tasks: Signal<[TaskItem]>

    func body(in scope: Scope) -> Element {
        let title = scope.signal("")

        HStack {
            TextField("New task", text: title)
            Button("Add") {
                guard !title.value.isEmpty else { return }
                let id = (tasks.value.map { $0.id }.max() ?? 0) + 1
                tasks.value.append(TaskItem(id: id, title: title.value))
                title.value = ""
            }
        }
    }
}

struct TaskRow: Component {
    let task: Computed<TaskItem>
    let tasks: Signal<[TaskItem]>

    func body(in scope: Scope) -> Element {
        HStack {
            Text { task.value.title }
            Button {
                tasks.value = tasks.value.map { item in
                    guard item.id == task.value.id else { return item }
                    return TaskItem(id: item.id, title: item.title, isDone: !item.isDone)
                }
            } label: {
                task.value.isDone ? "Reopen" : "Complete"
            }
            Button("Delete") { tasks.value.removeAll { $0.id == task.value.id } }
        }
    }
}

@main
struct Main {
    static func main() {
        WebApplication.run(TasksApp())
    }
}
