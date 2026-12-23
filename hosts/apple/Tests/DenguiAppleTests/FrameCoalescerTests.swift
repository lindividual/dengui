import XCTest
@testable import DenguiApple

@MainActor
final class FrameCoalescerTests: XCTestCase {
  func testKeyedLastWinsPreservesCausalOrderAcrossKeys() {
    var scheduled: [() -> Void] = []
    var cancels = 0
    var flushed: [[String]] = []

    let coalescer = DengFrameCoalescer<String>(
      scheduleFrame: { cb in
        scheduled.append(cb)
        return { cancels += 1 }
      },
      onFlush: { batch in
        flushed.append(batch)
      }
    )

    coalescer.enqueue("a1", key: "a")
    coalescer.enqueue("b1", key: "b")
    coalescer.enqueue("u1")
    coalescer.enqueue("a2", key: "a") // overwrites a1 and moves to tail

    XCTAssertEqual(scheduled.count, 1)
    XCTAssertEqual(coalescer.pendingCount, 3)
    XCTAssertTrue(flushed.isEmpty)

    scheduled[0]()
    XCTAssertEqual(coalescer.pendingCount, 0)
    XCTAssertEqual(flushed, [["b1", "u1", "a2"]])
    XCTAssertEqual(cancels, 1)
  }

  func testSingleItemFlushAndCancelAndReentrancy() {
    var scheduled: [() -> Void] = []
    var flushed: [[Int]] = []
    var ref: DengFrameCoalescer<Int>? = nil

    let coalescer = DengFrameCoalescer<Int>(
      scheduleFrame: { cb in
        scheduled.append(cb)
        return {}
      },
      onFlush: { batch in
        flushed.append(batch)
        // Re-entrant flush must be a safe no-op.
        ref?.flush()
      }
    )
    ref = coalescer

    coalescer.enqueue(42, key: "k")
    coalescer.flush()
    XCTAssertEqual(flushed, [[42]])
    XCTAssertEqual(coalescer.pendingCount, 0)

    coalescer.enqueue(1, key: "x")
    coalescer.enqueue(2, key: "y")
    coalescer.cancel()
    XCTAssertEqual(coalescer.pendingCount, 0)
    coalescer.flush()
    XCTAssertEqual(flushed.count, 1)
  }

  private static func makeMinimalDgw2Step(rev: Int32) -> Data {
    let r = UInt32(bitPattern: rev)
    let bytes: [UInt8] = [
      0x44, 0x47, 0x57, 0x32, // "DGW2"
      2, 1, 3, 0,             // version=2, kind=StepReply, flags=ok|changed
      0x01, 4, 0, 0, 0,       // tagRev, len=4
      UInt8(r & 0xFF),
      UInt8((r >> 8) & 0xFF),
      UInt8((r >> 16) & 0xFF),
      UInt8((r >> 24) & 0xFF),
    ]
    return Data(bytes)
  }

  func testOffMainThreadCoreDecodesOffMainAndCommitsInOrder() async {
    let core = DengCore<[String: JSONValue]>(initial: [:], offMainThread: true)
    XCTAssertTrue(core.isOffMainThread)

    final class Recorder: @unchecked Sendable {
      private let lock = NSLock()
      private var entries: [(rev: Int32, isMain: Bool)] = []
      func record(rev: Int32, isMain: Bool) {
        lock.lock()
        entries.append((rev, isMain))
        lock.unlock()
      }
      func snapshot() -> [(rev: Int32, isMain: Bool)] {
        lock.lock()
        defer { lock.unlock() }
        return entries
      }
    }

    let recorder = Recorder()
    for rev in Int32(1)...Int32(3) {
      let frame = Self.makeMinimalDgw2Step(rev: rev)
      core.submitOffMainBinaryFrame {
        recorder.record(rev: rev, isMain: Thread.isMainThread)
        return frame
      }
    }

    await core.awaitCoreIdle()

    let observed = recorder.snapshot()
    XCTAssertEqual(observed.map(\.rev), [1, 2, 3])
    XCTAssertTrue(observed.allSatisfy { !$0.isMain }, "Core decode must run off the main thread")
    XCTAssertEqual(core.rev, 3)
  }
}
