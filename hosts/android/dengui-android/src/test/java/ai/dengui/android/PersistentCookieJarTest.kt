package ai.dengui.android

import okhttp3.Cookie
import okhttp3.HttpUrl.Companion.toHttpUrl
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

private class InMemoryCookieStore : CookieStore {
  private var data: List<String> = emptyList()

  override fun loadAll(): List<String> = data

  override fun saveAll(serialized: List<String>) {
    data = serialized.toList()
  }

  override fun clear() {
    data = emptyList()
  }
}

class PersistentCookieJarTest {
  @Test
  fun mergesByCookieNameInsteadOfOverwritingHost() {
    val now = System.currentTimeMillis()
    val store = InMemoryCookieStore()
    val jar = PersistentCookieJar(store = store, clockMs = { now })
    val url = "https://api.madolumo.com/api/auth/email/verify-code".toHttpUrl()

    val c1 = Cookie.parse(url, "auth=tok1; Max-Age=3600; Path=/; HttpOnly")!!
    val c2 = Cookie.parse(url, "csrf=xyz; Max-Age=3600; Path=/")!!

    jar.saveFromResponse(url, listOf(c1))
    jar.saveFromResponse(url, listOf(c2))

    val loaded = jar.loadForRequest("https://api.madolumo.com/api/bots".toHttpUrl())
    assertEquals(2, loaded.size)
    assertEquals("tok1", loaded.first { it.name == "auth" }.value)
    assertEquals("xyz", loaded.first { it.name == "csrf" }.value)

    val c1Updated = Cookie.parse(url, "auth=tok2; Max-Age=3600; Path=/; HttpOnly")!!
    jar.saveFromResponse(url, listOf(c1Updated))
    val reloaded = jar.loadForRequest(url)
    assertEquals(2, reloaded.size)
    assertEquals("tok2", reloaded.first { it.name == "auth" }.value)
    assertEquals("xyz", reloaded.first { it.name == "csrf" }.value)
  }

  @Test
  fun persistsAcrossJarRestartsAndPrunesExpiredOrMaxAgeZero() {
    var now = System.currentTimeMillis()
    val store = InMemoryCookieStore()
    val url = "https://api.madolumo.com/api/auth/login".toHttpUrl()

    run {
      val jar1 = PersistentCookieJar(store = store, clockMs = { now })
      val persistent = Cookie.parse(url, "auth=session-abc; Max-Age=60; Path=/; HttpOnly; Secure")!!
      val sessionOnly = Cookie.parse(url, "ephemeral=tmp; Path=/")!!
      jar1.saveFromResponse(url, listOf(persistent, sessionOnly))
      assertEquals(2, jar1.loadForRequest(url).size)
    }

    val jar2 = PersistentCookieJar(store = store, clockMs = { now })
    val restored = jar2.loadForRequest(url)
    assertEquals(1, restored.size)
    assertEquals("auth", restored[0].name)
    assertEquals("session-abc", restored[0].value)
    assertTrue(restored[0].httpOnly)
    assertTrue(restored[0].secure)

    val deleteCookie = Cookie.parse(url, "auth=; Max-Age=0; Path=/")!!
    jar2.saveFromResponse(url, listOf(deleteCookie))
    assertEquals(0, jar2.loadForRequest(url).size)

    val jar3 = PersistentCookieJar(store = store, clockMs = { now })
    assertEquals(0, jar3.loadForRequest(url).size)

    val shortLived = Cookie.parse(url, "short=1; Max-Age=5; Path=/")!!
    jar3.saveFromResponse(url, listOf(shortLived))
    assertEquals(1, jar3.loadForRequest(url).size)
    now += 6_000L
    assertEquals(0, jar3.loadForRequest(url).size)
    assertEquals(0, PersistentCookieJar(store = store, clockMs = { now }).loadForRequest(url).size)
  }

  @Test
  fun clearCookiesRemovesAllOrScopedHostAndClearsStore() {
    val now = System.currentTimeMillis()
    val store = InMemoryCookieStore()
    val jar = PersistentCookieJar(store = store, clockMs = { now })
    val urlA = "https://a.example.com/".toHttpUrl()
    val urlB = "https://b.example.com/".toHttpUrl()

    jar.saveFromResponse(urlA, listOf(Cookie.parse(urlA, "auth=a; Max-Age=3600; Path=/")!!))
    jar.saveFromResponse(urlB, listOf(Cookie.parse(urlB, "auth=b; Max-Age=3600; Path=/")!!))

    jar.clearCookies("a.example.com")
    assertEquals(0, jar.loadForRequest(urlA).size)
    assertEquals(1, jar.loadForRequest(urlB).size)

    jar.clearCookies()
    assertEquals(0, jar.loadForRequest(urlB).size)
    assertEquals(0, PersistentCookieJar(store = store, clockMs = { now }).loadForRequest(urlB).size)
  }
}
