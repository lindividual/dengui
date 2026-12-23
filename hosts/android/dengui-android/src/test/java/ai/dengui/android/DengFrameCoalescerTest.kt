package ai.dengui.android

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class DengFrameCoalescerTest {
  @Test fun keyedLastWinsPreservesCausalOrderAcrossKeys() {
    val scheduled = mutableListOf<() -> Unit>()
    var cancels = 0
    val flushed = mutableListOf<List<String>>()

    val coalescer = DengFrameCoalescer<String>(
      scheduleFrame = { cb ->
        scheduled.add(cb)
        val cancel: () -> Unit = { cancels += 1 }
        cancel
      },
      onFlush = { batch -> flushed.add(batch) },
    )

    coalescer.enqueue("a1", key = "a")
    coalescer.enqueue("b1", key = "b")
    coalescer.enqueue("u1")
    coalescer.enqueue("a2", key = "a")

    assertEquals(1, scheduled.size)
    assertEquals(3, coalescer.pendingCount)
    assertTrue(flushed.isEmpty())

    scheduled[0]()
    assertEquals(0, coalescer.pendingCount)
    assertEquals(listOf(listOf("b1", "u1", "a2")), flushed)
    assertEquals(1, cancels)
  }

  @Test fun singleItemFlushCancelAndReentrancy() {
    val scheduled = mutableListOf<() -> Unit>()
    val flushed = mutableListOf<List<Int>>()
    lateinit var coalescer: DengFrameCoalescer<Int>

    coalescer = DengFrameCoalescer(
      scheduleFrame = { cb ->
        scheduled.add(cb)
        val cancel: () -> Unit = {}
        cancel
      },
      onFlush = { batch ->
        flushed.add(batch)
        // Re-entrant flush must be a safe no-op.
        coalescer.flush()
      },
    )

    coalescer.enqueue(42, key = "k")
    coalescer.flush()
    assertEquals(listOf(listOf(42)), flushed)
    assertEquals(0, coalescer.pendingCount)

    coalescer.enqueue(1, key = "x")
    coalescer.enqueue(2, key = "y")
    coalescer.cancel()
    assertEquals(0, coalescer.pendingCount)
    coalescer.flush()
    assertEquals(1, flushed.size)
  }
}
