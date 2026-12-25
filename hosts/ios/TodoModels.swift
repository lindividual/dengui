struct TodoItemVM: Decodable, Identifiable, Equatable, Sendable {
  let id: Int32
  let title: String
  let done: Bool
}

struct TodoCountsVM: Decodable, Equatable, Sendable {
  let all: Int
  let active: Int
  let done: Int
}

struct TodoViewModel: Decodable, Equatable, Sendable {
  let items: [TodoItemVM]
  let draft: String
  let canAdd: Bool
  let filter: String
  let counts: TodoCountsVM
  let canClearCompleted: Bool
  let emptyMessage: String
  let toast: String?
  let hydrated: Bool
  let compact: Bool

  enum CodingKeys: String, CodingKey {
    case items
    case draft
    case canAdd = "can_add"
    case filter
    case counts
    case canClearCompleted = "can_clear_completed"
    case emptyMessage = "empty_message"
    case toast
    case hydrated
    case compact
  }

  static func empty(compact: Bool) -> TodoViewModel {
    return TodoViewModel(
      items: [],
      draft: "",
      canAdd: false,
      filter: "all",
      counts: TodoCountsVM(all: 0, active: 0, done: 0),
      canClearCompleted: false,
      emptyMessage: "",
      toast: nil,
      hydrated: false,
      compact: compact
    )
  }
}

enum TodoFilter: String, CaseIterable, Identifiable {
  case all
  case active
  case done

  var id: String { rawValue }

  var label: String {
    switch self {
    case .all: return "All"
    case .active: return "Active"
    case .done: return "Done"
    }
  }
}

enum TodoEventPayload: Encodable {
  case editDraft(String)
  case add
  case toggle(Int32)
  case delete(Int32)
  case clearCompleted
  case setFilter(String)

  enum CodingKeys: String, CodingKey {
    case type
    case text
    case id
    case filter
  }

  func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .editDraft(let text):
      try container.encode("edit_draft", forKey: .type)
      try container.encode(text, forKey: .text)
    case .add:
      try container.encode("add", forKey: .type)
    case .toggle(let id):
      try container.encode("toggle", forKey: .type)
      try container.encode(id, forKey: .id)
    case .delete(let id):
      try container.encode("delete", forKey: .type)
      try container.encode(id, forKey: .id)
    case .clearCompleted:
      try container.encode("clear_completed", forKey: .type)
    case .setFilter(let filter):
      try container.encode("set_filter", forKey: .type)
      try container.encode(filter, forKey: .filter)
    }
  }
}
