package ai.dengui.compose

import ai.dengui.android.DengRowProvider
import ai.dengui.android.DengSemanticScreen
import ai.dengui.android.DengUiScreen
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import kotlinx.coroutines.flow.MutableStateFlow
import org.json.JSONArray
import org.json.JSONObject

// Conformance host. No app reducer, JNI bridge or activity-specific row UI.
private class FixtureRows(private val page: JSONObject) : DengRowProvider {
  private val descriptor = MutableStateFlow<Any?>(JSONObject()
    .put("count", page.getInt("total")).put("generation", page.getInt("generation")))

  override fun sliceFlow(key: String) = descriptor

  override fun readRows(key: String, offset: Int, limit: Int, generation: Int): JSONObject {
    require(key == "rows" && generation == page.getInt("generation"))
    val items = page.getJSONArray("items")
    val selected = JSONArray()
    repeat(limit) { selected.put(items.getJSONObject(offset + it)) }
    return JSONObject(page.toString()).put("items", selected).put("offset", offset)
  }
}

class MainActivity : ComponentActivity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    val fixture = assets.open("inventory.json").bufferedReader().use { JSONObject(it.readText()) }
    val form = fixture.getJSONObject("screen")
    val items = form.getJSONArray("sections").getJSONObject(0).getJSONArray("items")
    val query = (0 until items.length()).map { items.getJSONObject(it) }.single { it.optString("id") == "query" }
    val rows = FixtureRows(fixture.getJSONObject("page"))
    setContent {
      var screen by remember { mutableStateOf(DengUiScreen.fromJson(form)) }
      var received by remember { mutableStateOf(listOf<String>()) }
      MaterialTheme {
        Column {
          DengSemanticScreen(
            screen = screen,
            resolveText = { key, _ -> key },
            dispatch = { event ->
              val edit = event.optJSONObject("\$dengui_input")
              if (edit == null) {
                received = received + event.getJSONObject("\$dengui_row").getString("id")
              } else {
                check(edit.getString("id") == "query")
                val value = edit.getString("value")
                query.put("value", value)
                screen = DengUiScreen.fromJson(form)
                received = listOf("query=$value")
              }
            },
            modifier = Modifier.weight(1f),
            rowProvider = rows,
          )
          Text("Events: " + received.joinToString(","))
        }
      }
    }
  }
}
