package ai.dengui.android

import androidx.activity.compose.BackHandler
import androidx.compose.runtime.Composable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.remember
import org.json.JSONObject

/** Only visit IDs cross the host boundary. Never reconstruct routes from IDs. */
data class DengRoutePath(
    val version: Int,
    val tab: Int,
    val path: List<Int>,
    val retained: Set<Int>,
    val presented: Boolean,
    internal val duplicateRetained: Boolean = false,
) {
    val current get() = path.lastOrNull()
    val canGoBack get() = presented || path.size > 1
    val valid: Boolean
        get() = !duplicateRetained && tab >= 0 && path.size in 1..65 &&
            retained.size in path.size..1024 &&
            path.toSet().size == path.size && path.all { it in retained }

    companion object {
        fun read(node: JSONObject): DengRoutePath {
            fun ids(key: String): List<Int> {
                val array = node.optJSONArray(key) ?: return emptyList()
                return List(array.length()) { array.getInt(it) }
            }
            val retainedList = ids("retained")
            val retainedSet = retainedList.toSet()
            return DengRoutePath(node.optInt("version"), node.optInt("tab"), ids("path"),
                retainedSet, node.optBoolean("presented"), retainedList.size != retainedSet.size)
        }
    }
}

/** Inline hosts delegate system Back to the same reducer as the visible button. */
@Composable
fun DengRouteBackHandler(path: DengRoutePath, handleRoot: Boolean = false, back: (Int) -> Unit) {
    BackHandler(enabled = path.canGoBack || handleRoot) { back(path.version) }
}

/** Keep viewport state in memory while a visit belongs to any tab. */
@Composable
fun <T : Any> rememberDengVisit(path: DengRoutePath, create: () -> T): T {
    val cache = remember { mutableMapOf<Int, T>() }
    val id = path.current
    val value = remember(id) { cache[id] ?: create() }
    SideEffect {
        cache.keys.retainAll(path.retained)
        if (id != null && id in path.retained) cache[id] = value
    }
    return value
}
