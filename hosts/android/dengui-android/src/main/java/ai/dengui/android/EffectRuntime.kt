package ai.dengui.android

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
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

class InMemoryCookieJar : CookieJar {
  private val store = ConcurrentHashMap<String, List<Cookie>>()

  override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
    store[url.host] = cookies
  }

  override fun loadForRequest(url: HttpUrl): List<Cookie> {
    return store[url.host] ?: emptyList()
  }
}

class EffectRuntime(
  private val context: Context,
  prefsName: String = "dengui_storage",
  dbName: String = "dengui.sqlite",
  val httpClient: OkHttpClient = OkHttpClient.Builder()
    .cookieJar(InMemoryCookieJar())
    .build(),
) {
  private val prefs = context.applicationContext.getSharedPreferences(prefsName, Context.MODE_PRIVATE)
  private val dbFile = context.applicationContext.getDatabasePath(dbName)
  private var db: SQLiteDatabase? = null
  private val dbLock = Any()
  private val handlers = ConcurrentHashMap<String, EffectHandler>()

  var subscriptionRuntime: SubscriptionRuntime? = null

  init {
    registerBuiltins()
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
    register("storage.get") { payload ->
      val key = payload.optString("key", "")
      if (key.isEmpty()) {
        return@register JSONObject().put("ok", false).put("error", "missing key")
      }
      val value = prefs.getString(key, null)
      if (value == null) {
        JSONObject().put("ok", true).put("found", false).put("value", JSONObject.NULL)
      } else {
        JSONObject().put("ok", true).put("found", true).put("value", value)
      }
    }

    register("storage.set") { payload ->
      val key = payload.optString("key", "")
      if (key.isEmpty() || !payload.has("value")) {
        return@register JSONObject().put("ok", false).put("error", "missing key or value")
      }
      prefs.edit().putString(key, payload.optString("value", "")).commit()
      JSONObject().put("ok", true)
    }

    register("storage.remove") { payload ->
      val key = payload.optString("key", "")
      if (key.isEmpty()) {
        return@register JSONObject().put("ok", false).put("error", "missing key")
      }
      prefs.edit().remove(key).commit()
      JSONObject().put("ok", true)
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
}
