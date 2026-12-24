import SwiftUI

@MainActor
private final class FixtureRows: ObservableObject, DengRowProvider {
  @Published private(set) var screen: DengUiScreen
  private let form: NSMutableDictionary
  private let page: [String: Any]
  private let source: SliceBox<DengRowDescriptor>
  @Published var received: [String] = []

  init() {
    let url = Bundle.main.url(forResource: "inventory", withExtension: "json")!
    let data = try! Data(contentsOf: url)
    struct Fixture: Decodable { let screen: DengUiScreen }
    screen = try! JSONDecoder().decode(Fixture.self, from: data).screen
    let root = try! JSONSerialization.jsonObject(with: data, options: .mutableContainers) as! [String: Any]
    form = root["screen"] as! NSMutableDictionary
    page = root["page"] as! [String: Any]
    source = SliceBox(initial: DengRowDescriptor(
      count: page["total"] as! Int32, generation: page["generation"] as! Int32))
  }

  func descriptor(_ key: String) -> SliceBox<DengRowDescriptor> { source }

  func readRows(_ key: String, offset: Int, limit: Int, generation: Int) -> Data? {
    guard key == "rows", generation == source.value.generation,
          let items = page["items"] as? [[String: Any]] else { return nil }
    var response = page
    response["offset"] = offset
    response["items"] = Array(items.dropFirst(offset).prefix(limit))
    return try? JSONSerialization.data(withJSONObject: response)
  }

  func record(_ wire: String) {
    let event = try? JSONDecoder().decode(JSONValue.self, from: Data(wire.utf8))
    if let edit = event?["$dengui_text"], edit["id"] == .string("query"),
       case .string(let value) = edit["value"] {
      let section = (form["sections"] as! NSArray)[0] as! NSMutableDictionary
      let items = section["items"] as! [NSMutableDictionary]
      items.first { $0["id"] as? String == "query" }!["value"] = value
      let data = try! JSONSerialization.data(withJSONObject: form)
      screen = try! JSONDecoder().decode(DengUiScreen.self, from: data)
      received = ["query=" + value]
    } else if case .string(let id) = event?["$dengui_row"]?["id"] {
      received.append(id)
    } else {
      received.append("invalid")
    }
  }
}

struct InventoryTestView: View {
  @StateObject private var rows = FixtureRows()
  var body: some View {
    VStack {
      DengSemanticScreenView(screen: rows.screen, resolveText: { _, _ in "Done" },
                             dispatchJSON: rows.record, rowProvider: rows)
      Text("Events: " + rows.received.joined(separator: ","))
    }
  }
}
