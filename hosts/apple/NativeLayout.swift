import Foundation
import CoreGraphics

func nativeLayoutCommandLine(_ line: String, store: MirrorStore) -> String? {
  guard let data = line.data(using: .utf8),
        let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        object["cmd"] as? String == "native_layout" else { return nil }

  var frames: [[String: Any]] = []
  for (testId, rect) in store.nativeFrames.sorted(by: { $0.key < $1.key }) {
    frames.append([
      "test_id": testId,
      "x": Double(rect.origin.x),
      "y": Double(rect.origin.y),
      "w": Double(rect.size.width),
      "h": Double(rect.size.height),
    ])
  }

  var result: [String: Any] = [
    "cmd": "host_native_layout",
    "coordinate_space": "root_view_logical_points",
    "revision": store.nativeFrameRevision,
    "output_seq": store.geometryFlushedOutputSeq,
    "view_revision": store.nativeFramesViewRevision,
    "frames": frames,
  ]
  if let requestId = object["request_id"] { result["request_id"] = requestId }
  guard let out = try? JSONSerialization.data(withJSONObject: result) else { return nil }
  return String(data: out, encoding: .utf8)
}
