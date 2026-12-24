package ai.dengui.android

import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities

internal class DefaultNetworkState<N : Any>(private val emit: (Boolean) -> Unit) {
  private var current: N? = null
  private var reported: Boolean? = null
  private var callbackSeen = false
  private var closed = false

  @Synchronized fun initial(network: N?, internet: Boolean) {
    if (closed || callbackSeen) return
    current = network
    report(network != null && internet)
  }

  @Synchronized fun available(network: N) {
    if (closed) return
    callbackSeen = true
    current = network
  }

  @Synchronized fun capabilities(network: N, internet: Boolean) {
    if (closed || current != network) return
    callbackSeen = true
    report(internet)
  }

  @Synchronized fun lost(network: N) {
    if (closed || current != network) return
    callbackSeen = true
    current = null
    report(false)
  }

  @Synchronized fun close() { closed = true }

  private fun report(value: Boolean) {
    if (value == reported) return
    reported = value
    emit(value)
  }
}

internal class DefaultNetworkMonitor(
  private val context: Context?,
  emit: (Boolean) -> Unit,
) {
  private val state = DefaultNetworkState<Network>(emit)
  private var unregister: (() -> Unit)? = null
  private var stopped = false

  fun start() {
    val manager = try {
      context?.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
    } catch (_: SecurityException) {
      null
    }
    if (manager == null) {
      state.initial(null, false)
      return
    }
    val callback = object : ConnectivityManager.NetworkCallback() {
      override fun onAvailable(network: Network) = state.available(network)
      override fun onLost(network: Network) = state.lost(network)
      override fun onCapabilitiesChanged(network: Network, caps: NetworkCapabilities) {
        state.capabilities(network, caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET))
      }
    }
    synchronized(this) {
      if (stopped) return
      try {
        manager.registerDefaultNetworkCallback(callback)
        unregister = { manager.unregisterNetworkCallback(callback) }
      } catch (_: RuntimeException) {
      }
    }
    val initial = try {
      val active = manager.activeNetwork
      active to (active != null && manager.getNetworkCapabilities(active)
        ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true)
    } catch (_: RuntimeException) {
      null to false
    }
    state.initial(initial.first, initial.second)
  }

  fun stop() {
    state.close()
    val release = synchronized(this) {
      stopped = true
      unregister.also { unregister = null }
    }
    runCatching { release?.invoke() }
  }
}
