package ai.dengui.android

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class WireV3ConformanceTest {
  private fun loadFixture(): JSONObject =
    JSONObject(java.io.File("../../../testing/conformance/wire_v3.json").readText())

  @Test
  fun wireV3ConformanceAndAtomicPreflight() {
    val fixture = loadFixture()
    assertEquals(DengWireV3Protocol.VERSION, fixture.getInt("version"))

    val store = DengPrimitiveTreeStore()
    val mountAndUpdate = fixture.getJSONObject("mount_and_update")
    store.applyJson(mountAndUpdate.getJSONObject("initial"))
    assertEquals(1, store.rev)
    assertEquals(3, store.nodeCount)
    assertEquals(DengV3NodeSpec.Text("Count: 0"), store.node(2)?.spec)

    store.applyJson(mountAndUpdate.getJSONObject("update"))
    assertEquals(2, store.rev)
    assertEquals(DengV3NodeSpec.Text("Count: 1"), store.node(2)?.spec)

    store.applyJson(mountAndUpdate.getJSONObject("move"))
    assertEquals(listOf(3, 2), store.children(1))

    store.applyJson(mountAndUpdate.getJSONObject("remove"))
    assertEquals(listOf(2), store.children(1))
    assertNull(store.node(3))

    val invalids = fixture.getJSONArray("atomic_preflight_invalid")
    for (i in 0 until invalids.length()) {
      val entry = invalids.getJSONObject(i)
      val reason = entry.getString("reason")
      var threw = false
      try {
        store.applyJson(entry.getJSONObject("message"))
      } catch (_: IllegalArgumentException) {
        threw = true
      }
      assertTrue("Expected preflight rejection for $reason", threw)
      assertEquals("Rev mutated after $reason", 4, store.rev)
      assertEquals("State mutated after $reason", DengV3NodeSpec.Text("Count: 1"), store.node(2)?.spec)
    }

    store.applyJson(fixture.getJSONObject("reset_recovery"))
    assertEquals(5, store.rev)
    assertEquals(2, store.nodeCount)
    assertEquals(DengV3NodeSpec.Text("Recovered"), store.node(2)?.spec)
  }

  @Test
  fun analyticSpringConformance() {
    val sp = loadFixture().getJSONObject("analytic_spring")
    val cfg = DengV3SpringConfig(
      stiffness = sp.getDouble("stiffness"),
      damping = sp.getDouble("damping"),
      mass = sp.getDouble("mass"),
    )
    val from = sp.getDouble("from")
    val to = sp.getDouble("to")
    val samples = sp.getJSONArray("samples")
    for (i in 0 until samples.length()) {
      val s = samples.getJSONObject(i)
      val t = s.getDouble("t")
      val expected = s.getDouble("expected")
      val actual = cfg.evaluate(from, to, t)
      assertTrue(
        "Spring mismatch at t=$t: got $actual, expected $expected",
        abs(actual - expected) < 1e-6,
      )
    }
  }

  @Test
  fun v3BridgeHostRoundtrip() {
    val received = mutableListOf<String>()
    var nextRev = 1
    val host = DengV3BridgeHost(
      snapshotFn = {
        val rev = nextRev++
        """{"version":3,"rev":$rev,"ops":[{"op":"mount","id":1,"parent":0,"index":0,"spec":{"kind":"text","text":"Play"}}]}"""
      },
      dispatchFn = { json ->
        received.add(json)
        if (json.contains("bad_action")) {
          """{"error":"unknown action"}"""
        } else {
          val rev = nextRev++
          """{"version":3,"rev":$rev,"ops":[{"op":"update_props","id":1,"spec":{"kind":"text","text":"Pause"}}]}"""
        }
      },
      setEnvFn = {
        val rev = nextRev++
        """{"version":3,"rev":$rev,"ops":[{"op":"update_props","id":1,"spec":{"kind":"text","text":"Compact"}}]}"""
      },
      resetFn = {
        val rev = nextRev++
        """{"version":3,"rev":$rev,"ops":[{"op":"reset","root":{"spec":{"kind":"text","text":"Recovered"}}}]}"""
      },
    )

    host.start()
    assertEquals(1, host.store.rev)
    assertEquals(DengV3NodeSpec.Text("Play"), host.store.node(1)?.spec)

    host.sendAction("toggle_play", 1)
    assertEquals(2, host.store.rev)
    assertEquals(DengV3NodeSpec.Text("Pause"), host.store.node(1)?.spec)
    assertTrue(received.last().contains("dengui.action"))
    assertTrue(received.last().contains("\"node\":1"))
    assertTrue(!received.last().contains("node_id"))

    host.sendInput("search_query", 1, "Velvet")
    assertEquals(3, host.store.rev)
    assertTrue(received.last().contains("dengui.input"))
    assertTrue(received.last().contains("\"node\":1"))
    assertTrue(!received.last().contains("node_id"))

    var threw = false
    try {
      host.sendAction("bad_action", 1)
    } catch (_: IllegalArgumentException) {
      threw = true
    }
    assertTrue(threw)
    assertEquals("unknown action", host.lastError)
    assertEquals(3, host.store.rev)

    host.setEnv(375, 812, "compact")
    assertEquals(DengV3NodeSpec.Text("Compact"), host.store.node(1)?.spec)
    assertNull(host.lastError)

    host.reset()
    assertEquals(DengV3NodeSpec.Text("Recovered"), host.store.node(1)?.spec)
  }

  @Test
  fun hoverRotateDrawerAndHeroDetection() {
    val store = DengPrimitiveTreeStore()
    store.applyJson(
      JSONObject(
        """
        {
          "version": 3,
          "rev": 1,
          "ops": [
            {
              "op": "mount",
              "id": 1,
              "parent": 0,
              "index": 0,
              "spec": { "kind": "column" },
              "modifiers": [
                { "kind": "hover_style", "scale": 1.05, "rotate": -2.5 },
                { "kind": "matched_id", "id": "album:1" }
              ]
            },
            {
              "op": "mount",
              "id": 2,
              "parent": 0,
              "index": 1,
              "spec": { "kind": "modal", "open": true, "on_dismiss": "close" },
              "modifiers": [
                { "kind": "presentation", "style": "drawer" }
              ]
            }
          ]
        }
        """.trimIndent(),
      ),
    )
    assertEquals(
      DengV3Modifier.HoverStyle(null, 1.05, null, -2.5),
      store.node(1)?.modifiers?.first(),
    )
    assertEquals(
      DengV3Modifier.Presentation(DengV3ModalStyle.Drawer, null),
      store.node(2)?.modifiers?.first(),
    )
    assertTrue(store.lastHeroTransitionIds.isEmpty())

    store.applyJson(
      JSONObject(
        """
        {
          "version": 3,
          "rev": 2,
          "ops": [
            { "op": "remove", "id": 1 },
            {
              "op": "mount",
              "id": 3,
              "parent": 0,
              "index": 0,
              "spec": { "kind": "column" },
              "modifiers": [{ "kind": "matched_id", "id": "album:1" }]
            }
          ]
        }
        """.trimIndent(),
      ),
    )
    assertEquals(setOf("album:1"), store.lastHeroTransitionIds)
  }

  @Test
  fun virtualListDecodingAndChildMounting() {
    val store = DengPrimitiveTreeStore()
    store.applyJson(
      JSONObject(
        """
        {
          "version": 3,
          "rev": 1,
          "ops": [
            {
              "op": "mount",
              "id": 1,
              "parent": 0,
              "index": 0,
              "spec": { "kind": "virtual_list", "horizontal": false, "item_extent": 52.0, "overscan": 3 }
            },
            {
              "op": "mount",
              "id": 2,
              "parent": 1,
              "index": 0,
              "spec": { "kind": "text", "text": "Row 0" }
            }
          ]
        }
        """.trimIndent(),
      ),
    )
    assertEquals(DengV3NodeSpec.VirtualList(false, 52.0, 3), store.node(1)?.spec)
    assertEquals(listOf(2), store.children(1))
  }

  @Test
  fun effectsFullEnvAndInputOnSubmit() {
    val runtime = EffectRuntime(android.content.ContextWrapper(null))
    runtime.register("custom.echo") { payload ->
      JSONObject().put("echo", payload.optString("msg", ""))
    }
    var lastEnvJson = ""
    val resolvedLatch = java.util.concurrent.CountDownLatch(1)
    var resolvedPayload = ""
    var rev = 1

    val host = DengV3BridgeHost(
      snapshotFn = {
        val r = rev++
        """
        {
          "version": 3,
          "rev": $r,
          "ops": [
            {
              "op": "mount",
              "id": 1,
              "parent": 0,
              "index": 0,
              "spec": { "kind": "input", "value": "", "placeholder": "Search", "action": "q", "input_kind": "search", "disabled": false, "on_submit": "do_search" }
            }
          ],
          "effects": [
            { "id": 10, "kind": "custom.echo", "payload": { "msg": "hi" }, "expects_result": true }
          ]
        }
        """.trimIndent()
      },
      dispatchFn = { """{"version":3,"rev":${rev++},"ops":[]}""" },
      resolveFn = { id, json ->
        if (id == 10) {
          resolvedPayload = json
          resolvedLatch.countDown()
        }
        """{"version":3,"rev":${rev++},"ops":[{"op":"mount","id":2,"parent":0,"index":1,"spec":{"kind":"text","text":"Echoed"}}]}"""
      },
      setEnvFn = { json ->
        lastEnvJson = json
        """{"version":3,"rev":${rev++},"ops":[]}"""
      },
      effectRuntime = runtime,
    )

    host.start()
    assertEquals(
      DengV3NodeSpec.Input("", "Search", "q", DengV3InputKind.Search, false, "do_search"),
      host.store.node(1)?.spec,
    )
    assertTrue(resolvedLatch.await(3, java.util.concurrent.TimeUnit.SECONDS))
    val deadline = System.currentTimeMillis() + 2000L
    while (host.store.node(2)?.spec != DengV3NodeSpec.Text("Echoed") && System.currentTimeMillis() < deadline) {
      Thread.sleep(10)
    }
    assertTrue(resolvedPayload.contains("\"echo\":\"hi\""))
    assertEquals(DengV3NodeSpec.Text("Echoed"), host.store.node(2)?.spec)

    host.setEnv(390, 844, "compact", colorScheme = "dark", reduceMotion = true, locale = "zh-CN")
    assertTrue(lastEnvJson.contains("\"color_scheme\":\"dark\""))
    assertTrue(lastEnvJson.contains("\"reduce_motion\":true"))
    assertTrue(lastEnvJson.contains("\"locale\":\"zh-CN\""))
    host.shutdown()
  }
}
