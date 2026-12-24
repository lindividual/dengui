package ai.dengui.android

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.SharedPreferences
import android.content.pm.ApplicationInfo
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.asRequestBody
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.ConcurrentHashMap

typealias EffectHandler = suspend (JSONObject) -> JSONObject

// Queue on the calling thread before switching to IO. A subsequent read must
// observe an earlier write even when both arrived in a single core step.
internal class StorageEffects(
  private val read: (String) -> String?,
  private val commit: (String, String?) -> Boolean,
) {
  private val queue = Mutex()

  suspend fun get(payload: JSONObject): JSONObject {
    val key = payload.optString("key", "")
    if (key.isEmpty()) return failure("missing key")
    val value = queue.withLock { withContext(Dispatchers.IO) { read(key) } }
    return JSONObject().put("ok", true)
      .put("found", value != null).put("value", value ?: JSONObject.NULL)
  }

  suspend fun set(payload: JSONObject): JSONObject {
    val key = payload.optString("key", "")
    if (key.isEmpty() || !payload.has("value")) return failure("missing key or value")
    return write(key, payload.optString("value", ""))
  }

  suspend fun remove(payload: JSONObject): JSONObject {
    val key = payload.optString("key", "")
    if (key.isEmpty()) return failure("missing key")
    return write(key, null)
  }

  private suspend fun write(key: String, value: String?): JSONObject {
    val saved = queue.withLock { withContext(Dispatchers.IO) { commit(key, value) } }
    return if (saved) JSONObject().put("ok", true) else failure("storage commit failed")
  }

  private fun failure(message: String) = JSONObject().put("ok", false).put("error", message)
}

interface CookieStore {
  fun loadAll(): List<String>
  fun saveAll(serialized: List<String>)
  fun clear()
}

class SharedPreferencesCookieStore(
  private val prefs: SharedPreferences,
  private val key: String = "dengui_http_cookies",
) : CookieStore {
  override fun loadAll(): List<String> {
    val raw = prefs.getString(key, null) ?: return emptyList()
    return try {
      val arr = JSONArray(raw)
      buildList(arr.length()) {
        for (i in 0 until arr.length()) {
          val item = arr.optString(i, "")
          if (item.isNotEmpty()) add(item)
        }
      }
    } catch (_: Throwable) {
      emptyList()
    }
  }

  override fun saveAll(serialized: List<String>) {
    if (serialized.isEmpty()) {
      clear()
      return
    }
    val arr = JSONArray()
    for (entry in serialized) {
      arr.put(entry)
    }
    prefs.edit().putString(key, arr.toString()).commit()
  }

  override fun clear() {
    prefs.edit().remove(key).commit()
  }
}

open class PersistentCookieJar(
  private val store: CookieStore? = null,
  private val persistSessionCookies: Boolean = false,
  private val clockMs: () -> Long = { System.currentTimeMillis() },
) : CookieJar {
  constructor(
    prefs: SharedPreferences,
    key: String = "dengui_http_cookies",
    persistSessionCookies: Boolean = false,
    clockMs: () -> Long = { System.currentTimeMillis() },
  ) : this(SharedPreferencesCookieStore(prefs, key), persistSessionCookies, clockMs)

  private data class CookieKey(
    val name: String,
    val domain: String,
    val path: String,
  )

  private val lock = Any()
  private val cookies = LinkedHashMap<CookieKey, Cookie>()

  init {
    val loaded = store?.loadAll().orEmpty()
    if (loaded.isNotEmpty()) {
      val now = clockMs()
      var droppedExpired = false
      synchronized(lock) {
        for (raw in loaded) {
          val parsed = decodeCookie(raw)
          if (parsed == null || parsed.expiresAt <= now) {
            droppedExpired = true
            continue
          }
          cookies[CookieKey(parsed.name, parsed.domain, parsed.path)] = parsed
        }
        if (droppedExpired) {
          persistLocked()
        }
      }
    }
  }

  override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
    val now = clockMs()
    synchronized(lock) {
      var changed = pruneExpiredLocked(now)
      for (cookie in cookies) {
        val key = CookieKey(cookie.name, cookie.domain, cookie.path)
        if (cookie.expiresAt <= now) {
          if (this.cookies.remove(key) != null) {
            changed = true
          }
        } else {
          this.cookies[key] = cookie
          changed = true
        }
      }
      if (changed) {
        persistLocked()
      }
    }
  }

  override fun loadForRequest(url: HttpUrl): List<Cookie> {
    val now = clockMs()
    synchronized(lock) {
      if (pruneExpiredLocked(now)) {
        persistLocked()
      }
      return cookies.values
        .filter { it.matches(url) }
        .sortedByDescending { it.path.length }
    }
  }

  fun clearCookies(host: String? = null) {
    synchronized(lock) {
      if (host == null) {
        cookies.clear()
        store?.clear()
        return
      }
      val normalized = host.trim().lowercase()
      val it = cookies.entries.iterator()
      var removed = false
      while (it.hasNext()) {
        val cookie = it.next().value
        val domain = cookie.domain.lowercase()
        val matchesHost = domain == normalized ||
          (!cookie.hostOnly && normalized.endsWith(".$domain"))
        if (matchesHost) {
          it.remove()
          removed = true
        }
      }
      if (removed) {
        persistLocked()
      }
    }
  }

  fun snapshotCookies(): List<Cookie> {
    val now = clockMs()
    synchronized(lock) {
      if (pruneExpiredLocked(now)) {
        persistLocked()
      }
      return cookies.values.toList()
    }
  }

  private fun pruneExpiredLocked(nowMs: Long): Boolean {
    var removedPersistent = false
    val it = cookies.entries.iterator()
    while (it.hasNext()) {
      val c = it.next().value
      if (c.expiresAt <= nowMs) {
        if (c.persistent || persistSessionCookies) {
          removedPersistent = true
        }
        it.remove()
      }
    }
    return removedPersistent
  }

  private fun persistLocked() {
    val s = store ?: return
    val encoded = cookies.values
      .filter { it.persistent || persistSessionCookies }
      .map { encodeCookie(it) }
    s.saveAll(encoded)
  }

  private fun encodeCookie(cookie: Cookie): String {
    return JSONObject()
      .put("name", cookie.name)
      .put("value", cookie.value)
      .put("expires_at", cookie.expiresAt)
      .put("domain", cookie.domain)
      .put("path", cookie.path)
      .put("secure", cookie.secure)
      .put("http_only", cookie.httpOnly)
      .put("host_only", cookie.hostOnly)
      .toString()
  }

  private fun decodeCookie(raw: String): Cookie? {
    return try {
      val obj = JSONObject(raw)
      val name = obj.optString("name", "")
      val domain = obj.optString("domain", "")
      if (name.isEmpty() || domain.isEmpty()) return null
      val builder = Cookie.Builder()
        .name(name)
        .value(obj.optString("value", ""))
        .expiresAt(obj.optLong("expires_at", Long.MAX_VALUE))
        .path(obj.optString("path", "/"))
      if (obj.optBoolean("host_only", false)) {
        builder.hostOnlyDomain(domain)
      } else {
        builder.domain(domain)
      }
      if (obj.optBoolean("secure", false)) {
        builder.secure()
      }
      if (obj.optBoolean("http_only", false)) {
        builder.httpOnly()
      }
      builder.build()
    } catch (_: Throwable) {
      null
    }
  }
}

class InMemoryCookieJar(
  clockMs: () -> Long = { System.currentTimeMillis() },
) : PersistentCookieJar(store = null, persistSessionCookies = false, clockMs = clockMs)

class EffectRuntime(
  private val context: Context,
  prefsName: String = "dengui_storage",
  dbName: String = "dengui.sqlite",
  httpClient: OkHttpClient? = null,
  cookiePrefs: SharedPreferences? = null,
) {
  internal val appContext: Context = context.applicationContext ?: context
  // The UI can start without storage or networking. Default lazy is
  // synchronized because several effects can arrive on IO workers at once.
  private val prefs by lazy { appContext.getSharedPreferences(prefsName, Context.MODE_PRIVATE) }
  val cookieJar: PersistentCookieJar by lazy {
    val store = cookiePrefs
      ?: appContext.getSharedPreferences("${prefsName}_cookies", Context.MODE_PRIVATE)
    PersistentCookieJar(store)
  }
  val httpClient: OkHttpClient by lazy {
    httpClient ?: OkHttpClient.Builder().cookieJar(cookieJar).build()
  }
  private val dbFile by lazy { appContext.getDatabasePath(dbName) }
  private var db: SQLiteDatabase? = null
  private val dbLock = Any()
  private val handlers = ConcurrentHashMap<String, EffectHandler>()

  var subscriptionRuntime: SubscriptionRuntime? = null

  init {
    registerBuiltins()
  }

  fun clearCookies(host: String? = null) {
    cookieJar.clearCookies(host)
    val clientJar = httpClient.cookieJar
    if (clientJar !== cookieJar && clientJar is PersistentCookieJar) {
      clientJar.clearCookies(host)
    }
  }

  internal fun isAppDebuggable(): Boolean {
    return try {
      val appInfo = appContext.applicationInfo ?: return false
      (appInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
    } catch (_: Throwable) {
      false
    }
  }

  fun register(kind: String, handler: EffectHandler) {
    handlers[kind] = handler
  }

  suspend fun run(kind: String, payload: JSONObject): JSONObject {
    val handler = handlers[kind]
      ?: return JSONObject().put("ok", false).put("error", "unhandled effect kind: $kind")
    return handler(payload)
  }

  private fun openDb(): SQLiteDatabase {
    synchronized(dbLock) {
      db?.let { if (it.isOpen) return it }
      dbFile.parentFile?.mkdirs()
      val opened = SQLiteDatabase.openOrCreateDatabase(dbFile, null)
      db = opened
      return opened
    }
  }

  private fun bindArgs(arr: JSONArray?): Array<Any?> {
    if (arr == null || arr.length() == 0) return emptyArray()
    return Array(arr.length()) { idx ->
      if (arr.isNull(idx)) null else arr.get(idx)
    }
  }

  private fun registerBuiltins() {
    val storage = StorageEffects(
      read = { key -> prefs.getString(key, null) },
      commit = { key, value ->
        val editor = prefs.edit()
        if (value == null) editor.remove(key) else editor.putString(key, value)
        editor.commit()
      },
    )
    register("storage.get", storage::get)
    register("storage.set", storage::set)
    register("storage.remove", storage::remove)

    register(DengCapabilityKinds.SECURE_STORAGE_GET) { payload ->
      val key = payload.optString("key", "")
      if (key.isEmpty()) return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing key")
      val securePrefs = context.getSharedPreferences("dengui_secure_storage", Context.MODE_PRIVATE)
      val blob = securePrefs.getString(key, null)
        ?: return@register capabilityOk(JSONObject().put("found", false).put("value", JSONObject.NULL))
      return@register runCatching {
        val parts = blob.split(":", limit = 2)
        if (parts.size != 2) return@register capabilityError(DengCapabilityErrorCode.IoError, "corrupt secure storage record")
        val iv = android.util.Base64.decode(parts[0], android.util.Base64.NO_WRAP)
        val ciphertext = android.util.Base64.decode(parts[1], android.util.Base64.NO_WRAP)
        val cipher = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(javax.crypto.Cipher.DECRYPT_MODE, getOrCreateSecureKey(), javax.crypto.spec.GCMParameterSpec(128, iv))
        val plain = String(cipher.doFinal(ciphertext), Charsets.UTF_8)
        capabilityOk(JSONObject().put("found", true).put("value", plain))
      }.getOrElse { err ->
        capabilityError(DengCapabilityErrorCode.Unsupported, "android keystore unavailable: ${err.message ?: "unknown"}")
      }
    }

    register(DengCapabilityKinds.SECURE_STORAGE_SET) { payload ->
      val key = payload.optString("key", "")
      if (key.isEmpty() || !payload.has("value") || payload.isNull("value")) {
        return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing key or value")
      }
      val value = payload.getString("value")
      return@register runCatching {
        val cipher = javax.crypto.Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(javax.crypto.Cipher.ENCRYPT_MODE, getOrCreateSecureKey())
        val ivB64 = android.util.Base64.encodeToString(cipher.iv, android.util.Base64.NO_WRAP)
        val ctB64 = android.util.Base64.encodeToString(cipher.doFinal(value.toByteArray(Charsets.UTF_8)), android.util.Base64.NO_WRAP)
        val securePrefs = context.getSharedPreferences("dengui_secure_storage", Context.MODE_PRIVATE)
        if (!securePrefs.edit().putString(key, "$ivB64:$ctB64").commit()) {
          return@register capabilityError(DengCapabilityErrorCode.IoError, "secure storage write failed")
        }
        capabilityOk(JSONObject().put("saved", true))
      }.getOrElse { err ->
        capabilityError(DengCapabilityErrorCode.Unsupported, "android keystore unavailable: ${err.message ?: "unknown"}")
      }
    }

    register(DengCapabilityKinds.SECURE_STORAGE_REMOVE) { payload ->
      val key = payload.optString("key", "")
      if (key.isEmpty()) return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing key")
      val securePrefs = context.getSharedPreferences("dengui_secure_storage", Context.MODE_PRIVATE)
      securePrefs.edit().remove(key).commit()
      capabilityOk(JSONObject().put("removed", true))
    }

    registerPermissionPlugin(AndroidSystemPermissions(context))

    register(DengCapabilityKinds.BIOMETRICS_AUTHENTICATE) { _ ->
      capabilityError(DengCapabilityErrorCode.Unsupported, "biometrics.authenticate requires a host plugin")
    }
    register(DengCapabilityKinds.SHARE_SHEET) { _ ->
      capabilityError(DengCapabilityErrorCode.Unsupported, "share.sheet requires a host plugin")
    }
    register(DengCapabilityKinds.FILE_PICKER_PICK) { _ ->
      capabilityError(DengCapabilityErrorCode.Unsupported, "file_picker.pick requires a host plugin")
    }
    register(DengCapabilityKinds.NOTIFICATIONS_SCHEDULE) { _ ->
      capabilityError(DengCapabilityErrorCode.Unsupported, "notifications.schedule requires a host plugin")
    }
    register(DengCapabilityKinds.NOTIFICATIONS_CANCEL) { _ ->
      capabilityError(DengCapabilityErrorCode.Unsupported, "notifications.cancel requires a host plugin")
    }

    register("timer.after") { payload ->
      val ms = payload.optLong("ms", 0L).coerceAtLeast(0L)
      delay(ms)
      JSONObject().put("ok", true)
    }

    register("clipboard.write") { payload ->
      val text = payload.optString("text", "")
      withContext(Dispatchers.Main) {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        cm?.setPrimaryClip(ClipData.newPlainText("dengui", text))
      }
      JSONObject().put("ok", true)
    }

    register("http.request") { payload ->
      val url = payload.optString("url", "")
      val method = payload.optString("method", "GET")
      if (url.isEmpty()) {
        return@register JSONObject().put("ok", false).put("error", "invalid url")
      }
      withContext(Dispatchers.IO) {
        try {
          val builder = Request.Builder().url(url)
          val headers = payload.optJSONObject("headers")
          if (headers != null) {
            val keys = headers.keys()
            while (keys.hasNext()) {
              val k = keys.next()
              builder.addHeader(k, headers.optString(k, ""))
            }
          }
          val bodyText = if (payload.has("body") && !payload.isNull("body")) payload.optString("body") else null
          val reqBody = bodyText?.toRequestBody("application/json; charset=utf-8".toMediaType())
          builder.method(method, reqBody)
          httpClient.newCall(builder.build()).execute().use { resp ->
            val text = resp.body?.string() ?: ""
            JSONObject()
              .put("ok", resp.isSuccessful)
              .put("status", resp.code)
              .put("body", text)
          }
        } catch (t: Throwable) {
          JSONObject().put("ok", false).put("error", t.message ?: "http error")
        }
      }
    }

    register("http.upload") { payload ->
      val url = payload.optString("url", "")
      val filePath = payload.optString("file_path", "")
      val fieldName = payload.optString("field_name", "file")
      if (url.isEmpty() || filePath.isEmpty()) {
        return@register JSONObject().put("ok", false).put("error", "missing url or file_path")
      }
      withContext(Dispatchers.IO) {
        try {
          val file = File(filePath)
          val multipart = MultipartBody.Builder()
            .setType(MultipartBody.FORM)
            .addFormDataPart(
              fieldName,
              file.name,
              file.asRequestBody("application/octet-stream".toMediaType()),
            )
            .build()
          val builder = Request.Builder().url(url).post(multipart)
          val headers = payload.optJSONObject("headers")
          if (headers != null) {
            val keys = headers.keys()
            while (keys.hasNext()) {
              val k = keys.next()
              builder.addHeader(k, headers.optString(k, ""))
            }
          }
          httpClient.newCall(builder.build()).execute().use { resp ->
            JSONObject()
              .put("ok", resp.isSuccessful)
              .put("status", resp.code)
              .put("body", resp.body?.string() ?: "")
          }
        } catch (t: Throwable) {
          JSONObject().put("ok", false).put("error", t.message ?: "upload error")
        }
      }
    }

    register("http.download") { payload ->
      val url = payload.optString("url", "")
      val destPath = payload.optString("dest_path", "")
      if (url.isEmpty() || destPath.isEmpty()) {
        return@register JSONObject().put("ok", false).put("error", "missing url or dest_path")
      }
      withContext(Dispatchers.IO) {
        try {
          val builder = Request.Builder().url(url)
          val headers = payload.optJSONObject("headers")
          if (headers != null) {
            val keys = headers.keys()
            while (keys.hasNext()) {
              val k = keys.next()
              builder.addHeader(k, headers.optString(k, ""))
            }
          }
          httpClient.newCall(builder.build()).execute().use { resp ->
            if (!resp.isSuccessful) {
              return@withContext JSONObject().put("ok", false).put("status", resp.code)
            }
            val dest = File(destPath)
            dest.parentFile?.mkdirs()
            resp.body?.byteStream()?.use { input ->
              FileOutputStream(dest).use { output -> input.copyTo(output) }
            }
            JSONObject()
              .put("ok", true)
              .put("status", resp.code)
              .put("dest_path", dest.absolutePath)
          }
        } catch (t: Throwable) {
          JSONObject().put("ok", false).put("error", t.message ?: "download error")
        }
      }
    }

    register("file.stat") { payload ->
      val path = payload.optString("path", "")
      if (path.isEmpty()) return@register JSONObject().put("ok", false).put("error", "missing path")
      val f = File(path)
      JSONObject()
        .put("ok", true)
        .put("exists", f.exists())
        .put("size", if (f.exists()) f.length() else 0L)
        .put("is_dir", f.isDirectory)
    }

    register("file.delete") { payload ->
      val path = payload.optString("path", "")
      if (path.isEmpty()) return@register JSONObject().put("ok", false).put("error", "missing path")
      val f = File(path)
      val ok = !f.exists() || f.deleteRecursively()
      JSONObject().put("ok", ok)
    }

    register("file.copy") { payload ->
      val src = payload.optString("src", "")
      val dst = payload.optString("dst", "")
      if (src.isEmpty() || dst.isEmpty()) {
        return@register JSONObject().put("ok", false).put("error", "missing src or dst")
      }
      try {
        val target = File(dst)
        target.parentFile?.mkdirs()
        File(src).copyTo(target, overwrite = true)
        JSONObject().put("ok", true)
      } catch (t: Throwable) {
        JSONObject().put("ok", false).put("error", t.message ?: "copy failed")
      }
    }

    register("db.exec") { payload ->
      val sql = payload.optString("sql", "")
      if (sql.isEmpty()) return@register JSONObject().put("ok", false).put("error", "missing sql")
      withContext(Dispatchers.IO) {
        try {
          synchronized(dbLock) {
            val database = openDb()
            val args = bindArgs(payload.optJSONArray("params"))
            if (args.isEmpty()) database.execSQL(sql) else database.execSQL(sql, args)
          }
          JSONObject().put("ok", true)
        } catch (t: Throwable) {
          JSONObject().put("ok", false).put("error", t.message ?: "db.exec failed")
        }
      }
    }

    register("db.query") { payload ->
      val sql = payload.optString("sql", "")
      if (sql.isEmpty()) return@register JSONObject().put("ok", false).put("error", "missing sql")
      withContext(Dispatchers.IO) {
        try {
          val rows = JSONArray()
          synchronized(dbLock) {
            val database = openDb()
            val arr = payload.optJSONArray("params")
            val strArgs = if (arr == null || arr.length() == 0) {
              null
            } else {
              Array(arr.length()) { idx -> arr.optString(idx, "") }
            }
            database.rawQuery(sql, strArgs).use { cursor ->
              while (cursor.moveToNext()) {
                val row = JSONObject()
                for (c in 0 until cursor.columnCount) {
                  val name = cursor.getColumnName(c)
                  when (cursor.getType(c)) {
                    Cursor.FIELD_TYPE_NULL -> row.put(name, JSONObject.NULL)
                    Cursor.FIELD_TYPE_INTEGER -> row.put(name, cursor.getLong(c))
                    Cursor.FIELD_TYPE_FLOAT -> row.put(name, cursor.getDouble(c))
                    Cursor.FIELD_TYPE_STRING -> row.put(name, cursor.getString(c))
                    else -> row.put(name, cursor.getString(c) ?: "")
                  }
                }
                rows.put(row)
              }
            }
          }
          JSONObject().put("ok", true).put("rows", rows)
        } catch (t: Throwable) {
          JSONObject().put("ok", false).put("error", t.message ?: "db.query failed")
        }
      }
    }

    register("db.batch") { payload ->
      val stmts = payload.optJSONArray("statements")
        ?: return@register JSONObject().put("ok", false).put("error", "missing statements")
      withContext(Dispatchers.IO) {
        try {
          synchronized(dbLock) {
            val database = openDb()
            database.beginTransaction()
            try {
              for (i in 0 until stmts.length()) {
                val st = stmts.getJSONObject(i)
                val sql = st.optString("sql", "")
                val args = bindArgs(st.optJSONArray("params"))
                if (args.isEmpty()) database.execSQL(sql) else database.execSQL(sql, args)
              }
              database.setTransactionSuccessful()
            } finally {
              database.endTransaction()
            }
          }
          JSONObject().put("ok", true).put("applied", stmts.length())
        } catch (t: Throwable) {
          JSONObject().put("ok", false).put("error", t.message ?: "db.batch failed")
        }
      }
    }

    register("db.migrate") { payload ->
      val migs = payload.optJSONArray("migrations")
        ?: return@register JSONObject().put("ok", false).put("error", "missing migrations")
      withContext(Dispatchers.IO) {
        try {
          synchronized(dbLock) {
            val database = openDb()
            val fromVer = database.version
            var toVer = fromVer
            var applied = 0
            val list = (0 until migs.length())
              .map { migs.getJSONObject(it) }
              .filter { it.optInt("version", 0) > fromVer }
              .sortedBy { it.optInt("version", 0) }
            if (list.isNotEmpty()) {
              database.beginTransaction()
              try {
                for (mig in list) {
                  val ver = mig.optInt("version", 0)
                  val stmts = mig.optJSONArray("statements") ?: JSONArray()
                  for (i in 0 until stmts.length()) {
                    val st = stmts.getJSONObject(i)
                    val sql = st.optString("sql", "")
                    val args = bindArgs(st.optJSONArray("params"))
                    if (args.isEmpty()) database.execSQL(sql) else database.execSQL(sql, args)
                  }
                  database.version = ver
                  toVer = ver
                  applied += 1
                }
                database.setTransactionSuccessful()
              } finally {
                database.endTransaction()
              }
            }
            JSONObject()
              .put("ok", true)
              .put("from_version", fromVer)
              .put("to_version", toVer)
              .put("applied", applied)
          }
        } catch (t: Throwable) {
          JSONObject().put("ok", false).put("error", t.message ?: "db.migrate failed")
        }
      }
    }

    register("ws.send") { payload ->
      val key = payload.optString("key", "")
      val subs = subscriptionRuntime
        ?: return@register JSONObject().put("ok", false).put("error", "missing subscription runtime")
      val msg = if (payload.has("message")) payload.get("message") else JSONObject.NULL
      subs.send(key, msg)
    }

    register("haptic.impact") { payload ->
      try {
        val style = payload.optString("style", "medium")
        val amp = when (style) {
          "light" -> 60
          "heavy" -> 220
          else -> 128
        }
        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
          (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
          @Suppress("DEPRECATION")
          context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
        vibrator?.vibrate(VibrationEffect.createOneShot(18L, amp))
      } catch (_: Throwable) {
      }
      JSONObject().put("ok", true)
    }
  }

  fun registerPermissionPlugin(plugin: DengPermissionPlugin) {
    register(DengCapabilityKinds.PERMISSION_CHECK) { payload ->
      val permission = payload.optString("permission", "")
      if (permission.isEmpty()) return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing permission")
      plugin.check(permission)
    }
    register(DengCapabilityKinds.PERMISSION_REQUEST) { payload ->
      val permission = payload.optString("permission", "")
      if (permission.isEmpty()) return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing permission")
      plugin.request(permission)
    }
  }

  fun registerSecureStoragePlugin(plugin: DengSecureStoragePlugin) {
    register(DengCapabilityKinds.SECURE_STORAGE_GET) { payload ->
      val key = payload.optString("key", "")
      if (key.isEmpty()) return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing key")
      plugin.get(key)
    }
    register(DengCapabilityKinds.SECURE_STORAGE_SET) { payload ->
      val key = payload.optString("key", "")
      if (key.isEmpty() || !payload.has("value") || payload.isNull("value")) {
        return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing key or value")
      }
      plugin.set(key, payload.getString("value"))
    }
    register(DengCapabilityKinds.SECURE_STORAGE_REMOVE) { payload ->
      val key = payload.optString("key", "")
      if (key.isEmpty()) return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing key")
      plugin.remove(key)
    }
  }

  fun registerBiometricsPlugin(plugin: DengBiometricsPlugin) {
    register(DengCapabilityKinds.BIOMETRICS_AUTHENTICATE) { payload ->
      val reason = payload.optString("reason", "")
      if (reason.isEmpty()) return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing reason")
      val allowFallback = if (payload.has("allow_fallback") && !payload.isNull("allow_fallback")) {
        payload.optBoolean("allow_fallback")
      } else {
        null
      }
      plugin.authenticate(reason, allowFallback)
    }
  }

  fun registerSharePlugin(plugin: DengSharePlugin) {
    register(DengCapabilityKinds.SHARE_SHEET) { payload ->
      val text = if (payload.has("text") && !payload.isNull("text")) payload.optString("text") else null
      val url = if (payload.has("url") && !payload.isNull("url")) payload.optString("url") else null
      val title = if (payload.has("title") && !payload.isNull("title")) payload.optString("title") else null
      plugin.share(text, url, title)
    }
  }

  fun registerFilePickerPlugin(plugin: DengFilePickerPlugin) {
    register(DengCapabilityKinds.FILE_PICKER_PICK) { payload ->
      val mimeTypes = if (payload.has("mime_types") && !payload.isNull("mime_types")) payload.optString("mime_types") else null
      val multiple = if (payload.has("multiple") && !payload.isNull("multiple")) payload.optBoolean("multiple") else null
      plugin.pick(mimeTypes, multiple)
    }
  }

  fun registerNotificationsPlugin(plugin: DengNotificationsPlugin) {
    register(DengCapabilityKinds.NOTIFICATIONS_SCHEDULE) { payload ->
      val id = payload.optString("id", "")
      val title = payload.optString("title", "")
      if (id.isEmpty() || title.isEmpty()) {
        return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing id or title")
      }
      val body = if (payload.has("body") && !payload.isNull("body")) payload.optString("body") else null
      val delayMs = if (payload.has("delay_ms") && !payload.isNull("delay_ms")) payload.optInt("delay_ms") else null
      plugin.schedule(id, title, body, delayMs)
    }
    register(DengCapabilityKinds.NOTIFICATIONS_CANCEL) { payload ->
      val id = payload.optString("id", "")
      if (id.isEmpty()) return@register capabilityError(DengCapabilityErrorCode.InvalidInput, "missing id")
      plugin.cancel(id)
    }
  }

  private fun capabilityOk(value: JSONObject): JSONObject =
    JSONObject().put("ok", true).put("value", value)

  private fun capabilityError(
    code: DengCapabilityErrorCode,
    message: String,
    retryable: Boolean = false,
  ): JSONObject = capabilityError(code.wire, message, retryable)

  private fun capabilityError(
    code: String,
    message: String,
    retryable: Boolean = false,
  ): JSONObject =
    JSONObject()
      .put("ok", false)
      .put(
        "error",
        JSONObject()
          .put("code", code)
          .put("message", message)
          .put("retryable", retryable),
      )

  private fun getOrCreateSecureKey(): javax.crypto.SecretKey {
    val alias = "dengui_secure_storage_key"
    val ks = java.security.KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    val existing = ks.getKey(alias, null) as? javax.crypto.SecretKey
    if (existing != null) return existing
    val spec = android.security.keystore.KeyGenParameterSpec.Builder(
      alias,
      android.security.keystore.KeyProperties.PURPOSE_ENCRYPT or
        android.security.keystore.KeyProperties.PURPOSE_DECRYPT,
    )
      .setBlockModes(android.security.keystore.KeyProperties.BLOCK_MODE_GCM)
      .setEncryptionPaddings(android.security.keystore.KeyProperties.ENCRYPTION_PADDING_NONE)
      .setKeySize(256)
      .build()
    val gen = javax.crypto.KeyGenerator.getInstance(
      android.security.keystore.KeyProperties.KEY_ALGORITHM_AES,
      "AndroidKeyStore",
    )
    gen.init(spec)
    return gen.generateKey()
  }
}

class AndroidSystemPermissions(private val context: Context) : DengPermissionPlugin {
  private fun resolveAndroidPermission(permission: String): Pair<Boolean, String?> = when (permission) {
    "camera" -> true to android.Manifest.permission.CAMERA
    "microphone" -> true to android.Manifest.permission.RECORD_AUDIO
    "location" -> true to android.Manifest.permission.ACCESS_FINE_LOCATION
    "contacts" -> true to android.Manifest.permission.READ_CONTACTS
    "photos" -> true to if (Build.VERSION.SDK_INT >= 33) {
      android.Manifest.permission.READ_MEDIA_IMAGES
    } else {
      android.Manifest.permission.READ_EXTERNAL_STORAGE
    }
    "notifications" -> true to if (Build.VERSION.SDK_INT >= 33) {
      android.Manifest.permission.POST_NOTIFICATIONS
    } else {
      null
    }
    else -> if (permission.startsWith("android.permission.")) {
      true to permission
    } else {
      false to null
    }
  }

  override suspend fun check(permission: String): JSONObject {
    val (known, androidPerm) = resolveAndroidPermission(permission)
    if (!known) {
      return JSONObject().put("ok", false).put(
        "error",
        JSONObject()
          .put("code", DengCapabilityErrorCode.Unsupported.wire)
          .put("message", "unsupported permission: $permission")
          .put("retryable", false),
      )
    }
    if (androidPerm == null) {
      return JSONObject().put("ok", true).put("value", JSONObject().put("status", "granted"))
    }
    return runCatching {
      val granted = context.checkSelfPermission(androidPerm) == android.content.pm.PackageManager.PERMISSION_GRANTED
      JSONObject().put("ok", true).put("value", JSONObject().put("status", if (granted) "granted" else "denied"))
    }.getOrElse { err ->
      JSONObject().put("ok", false).put(
        "error",
        JSONObject()
          .put("code", DengCapabilityErrorCode.Unsupported.wire)
          .put("message", "android permission check unavailable: ${err.message ?: "unknown"}")
          .put("retryable", false),
      )
    }
  }

  override suspend fun request(permission: String): JSONObject {
    val checked = check(permission)
    if (checked.optBoolean("ok", false) && checked.optJSONObject("value")?.optString("status") == "granted") {
      return checked
    }
    return JSONObject().put("ok", false).put(
      "error",
      JSONObject()
        .put("code", DengCapabilityErrorCode.Unsupported.wire)
        .put("message", "permission.request requires an Activity-bound DengPermissionPlugin for $permission")
        .put("retryable", false),
    )
  }
}
