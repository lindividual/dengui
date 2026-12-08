package ai.dengui.compose

import android.content.Context
import android.content.res.Configuration
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.Checkbox
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import ai.dengui.android.DebugServer
import ai.dengui.android.DengCore
import ai.dengui.android.EffectRuntime
import ai.dengui.android.SubscriptionRuntime
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.CountDownLatch
import java.util.concurrent.atomic.AtomicBoolean

data class TodoItemVM(
  val id: Int,
  val title: String,
  val done: Boolean,
)

data class TodoCountsVM(
  val all: Int,
  val active: Int,
  val done: Int,
)

data class TodoViewModel(
  val items: List<TodoItemVM>,
  val draft: String,
  val canAdd: Boolean,
  val filter: String,
  val counts: TodoCountsVM,
  val canClearCompleted: Boolean,
  val emptyMessage: String,
  val toast: String?,
  val hydrated: Boolean,
  val compact: Boolean,
) {
  companion object {
    val Empty = TodoViewModel(
      items = emptyList(),
      draft = "",
      canAdd = false,
      filter = "all",
      counts = TodoCountsVM(0, 0, 0),
      canClearCompleted = false,
      emptyMessage = "",
      toast = null,
      hydrated = false,
      compact = true,
    )

    fun fromJson(obj: JSONObject): TodoViewModel {
      val itemsArr = obj.optJSONArray("items") ?: JSONArray()
      val items = (0 until itemsArr.length()).map { idx ->
        val it = itemsArr.getJSONObject(idx)
        TodoItemVM(
          id = it.optInt("id", 0),
          title = it.optString("title", ""),
          done = it.optBoolean("done", false),
        )
      }
      val countsObj = obj.optJSONObject("counts") ?: JSONObject()
      val counts = TodoCountsVM(
        all = countsObj.optInt("all", 0),
        active = countsObj.optInt("active", 0),
        done = countsObj.optInt("done", 0),
      )
      return TodoViewModel(
        items = items,
        draft = obj.optString("draft", ""),
        canAdd = obj.optBoolean("can_add", false),
        filter = obj.optString("filter", "all"),
        counts = counts,
        canClearCompleted = obj.optBoolean("can_clear_completed", false),
        emptyMessage = obj.optString("empty_message", ""),
        toast = if (obj.isNull("toast")) null else obj.optString("toast"),
        hydrated = obj.optBoolean("hydrated", false),
        compact = obj.optBoolean("compact", true),
      )
    }
  }
}

private object TodoCoreHolder {
  private val lock = Any()
  @Volatile private var core: DengCore<TodoViewModel>? = null
  private val debugStarted = AtomicBoolean(false)

  fun obtain(context: Context): DengCore<TodoViewModel> {
    core?.let { return it }
    return synchronized(lock) {
      core ?: run {
        val effectRuntime = EffectRuntime(context.applicationContext)
        val subRuntime = SubscriptionRuntime(context.applicationContext, effectRuntime)
        val created = DengCore(
          initial = TodoViewModel.Empty,
          decodeViewModel = { TodoViewModel.fromJson(it) },
          effectRuntime = effectRuntime,
          subscriptionRuntime = subRuntime,
        )
        created.start()
        if (BuildConfig.DEBUG && debugStarted.compareAndSet(false, true)) {
          val mainHandler = Handler(Looper.getMainLooper())
          DebugServer.startIfEnabled(enabled = true, port = 9229) { line ->
            if (Looper.myLooper() == Looper.getMainLooper()) {
              created.handleDebugCommand(line)
            } else {
              var out = "{\"ok\":false,\"error\":\"main thread sync aborted\"}"
              val latch = CountDownLatch(1)
              mainHandler.post {
                out = created.handleDebugCommand(line)
                latch.countDown()
              }
              latch.await()
              out
            }
          }
        }
        core = created
        created
      }
    }
  }
}

class MainActivity : ComponentActivity() {
  private lateinit var core: DengCore<TodoViewModel>

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    core = TodoCoreHolder.obtain(applicationContext)
    pushEnvironment(lifecycle = "active")
    setContent {
      MaterialTheme {
        Surface(modifier = Modifier.fillMaxSize()) {
          TodoScreen(core)
        }
      }
    }
  }

  override fun onResume() {
    super.onResume()
    pushEnvironment(lifecycle = "active")
  }

  override fun onPause() {
    pushEnvironment(lifecycle = "background")
    super.onPause()
  }

  override fun onConfigurationChanged(newConfig: Configuration) {
    super.onConfigurationChanged(newConfig)
    pushEnvironment(lifecycle = "active")
  }

  private fun pushEnvironment(lifecycle: String) {
    val metrics = resources.displayMetrics
    val night = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
      Configuration.UI_MODE_NIGHT_YES
    val widthDp = metrics.widthPixels.toDouble() / metrics.density.toDouble()
    val heightDp = metrics.heightPixels.toDouble() / metrics.density.toDouble()
    core.setEnvironment(
      JSONObject()
        .put("os", "android")
        .put("host", "compose")
        .put("viewport_width", widthDp)
        .put("viewport_height", heightDp)
        .put("scale", metrics.density.toDouble())
        .put("color_scheme", if (night) "dark" else "light")
        .put("lifecycle", lifecycle)
        .put("locale", resources.configuration.locales.get(0)?.toLanguageTag() ?: ""),
    )
  }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun TodoScreen(core: DengCore<TodoViewModel>) {
  val vm by core.viewModel.collectAsState()
  val snackbarHostState = remember { SnackbarHostState() }

  LaunchedEffect(vm.toast) {
    val msg = vm.toast
    if (!msg.isNullOrEmpty()) {
      snackbarHostState.showSnackbar(msg)
    }
  }

  Scaffold(
    topBar = {
      TopAppBar(
        title = {
          Column {
            Text("dengui Todos")
            Text(
              "${vm.counts.active} open · ${vm.counts.done} done",
              style = MaterialTheme.typography.bodySmall,
            )
          }
        },
        actions = {
          if (vm.canClearCompleted) {
            TextButton(onClick = { core.dispatch(JSONObject().put("type", "clear_completed")) }) {
              Text("Clear Done")
            }
          }
        },
      )
    },
    snackbarHost = { SnackbarHost(snackbarHostState) },
  ) { innerPadding ->
    Column(
      modifier = Modifier
        .fillMaxSize()
        .padding(innerPadding),
    ) {
      Row(
        modifier = Modifier
          .fillMaxWidth()
          .padding(horizontal = 16.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
      ) {
        val filters = listOf(
          "all" to "All (${vm.counts.all})",
          "active" to "Active (${vm.counts.active})",
          "done" to "Done (${vm.counts.done})",
        )
        filters.forEach { (key, label) ->
          FilterChip(
            selected = vm.filter == key,
            onClick = { core.dispatch(JSONObject().put("type", "set_filter").put("filter", key)) },
            label = { Text(label) },
          )
        }
      }
      HorizontalDivider()

      Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
        if (vm.items.isEmpty()) {
          Text(
            vm.emptyMessage,
            modifier = Modifier.align(Alignment.Center).padding(24.dp),
            style = MaterialTheme.typography.bodyMedium,
          )
        } else {
          LazyColumn(modifier = Modifier.fillMaxSize()) {
            items(vm.items, key = { it.id }) { item ->
              Row(
                modifier = Modifier
                  .fillMaxWidth()
                  .padding(horizontal = 12.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
              ) {
                Checkbox(
                  checked = item.done,
                  onCheckedChange = {
                    core.dispatch(JSONObject().put("type", "toggle").put("id", item.id))
                  },
                )
                Text(
                  item.title,
                  modifier = Modifier.weight(1f),
                  textDecoration = if (item.done) TextDecoration.LineThrough else TextDecoration.None,
                )
                TextButton(
                  onClick = { core.dispatch(JSONObject().put("type", "delete").put("id", item.id)) },
                ) {
                  Text("Delete")
                }
              }
              HorizontalDivider()
            }
          }
        }
      }

      Row(
        modifier = Modifier
          .fillMaxWidth()
          .padding(12.dp),
        verticalAlignment = Alignment.CenterVertically,
      ) {
        OutlinedTextField(
          value = vm.draft,
          onValueChange = { text ->
            core.dispatch(JSONObject().put("type", "edit_draft").put("text", text))
          },
          modifier = Modifier.weight(1f),
          placeholder = { Text("What needs doing?") },
          singleLine = true,
          keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
          keyboardActions = KeyboardActions(
            onDone = {
              if (vm.canAdd) core.dispatch(JSONObject().put("type", "add"))
            },
          ),
        )
        Spacer(Modifier.width(8.dp))
        Button(
          onClick = { core.dispatch(JSONObject().put("type", "add")) },
          enabled = vm.canAdd,
        ) {
          Text("Add")
        }
      }
    }
  }
}
