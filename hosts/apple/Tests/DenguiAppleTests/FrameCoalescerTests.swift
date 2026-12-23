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
}
