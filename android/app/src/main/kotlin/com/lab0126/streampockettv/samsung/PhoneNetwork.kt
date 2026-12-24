package com.lab0126.streampockettv.samsung

import android.app.AppOpsManager
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.os.Build
import android.os.Process
import java.net.DatagramSocket
import java.net.Inet4Address
import java.net.InetAddress
import java.net.NetworkInterface

/** En qué wifi está el móvil, y cómo hacer que la app la use aunque el móvil prefiera los datos. */
class PhoneNetwork(private val context: Context) {
    private val connectivity = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

    @Volatile private var wifi: Network? = null
    private var following = false
    private var bound = false

    /** Si la app quiere hablar con la tele. Se recuerda para seguir por la wifi cuando vuelva ella, o cuando se vuelva a la app. */
    private var wanted = false

    private val callback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) = synchronized(this@PhoneNetwork) {
            wifi = network
            if (wanted) bind(network)
        }

        override fun onLost(network: Network) = synchronized(this@PhoneNetwork) {
            if (wifi == network) {
                wifi = null
                release()
            }
        }
    }

    /** Sigue a la wifi mientras la app se ve. La pide, para que el móvil no la suelte aunque no tenga internet. */
    @Synchronized
    fun start() {
        if (following) return
        val request = NetworkRequest.Builder().addTransportType(NetworkCapabilities.TRANSPORT_WIFI).build()
        following = runCatching { connectivity.requestNetwork(request, callback) }.isSuccess ||
            runCatching { connectivity.registerNetworkCallback(request, callback) }.isSuccess
    }

    /** Deja de seguirla y devuelve a la app la red normal del móvil. */
    @Synchronized
    fun stop() {
        if (following) runCatching { connectivity.unregisterNetworkCallback(callback) }
        following = false
        wifi = null
        release()
    }

    /** Lo que hace falta para decir qué le pasa a la conexión del móvil. */
    fun snapshot(): Map<String, Any?> = mapOf(
        "vpn" to hasVpn(),
        "allowed" to isAllowed(),
        "networks" to homeNetworks(),
    )

    /**
     * Manda por la wifi todo lo que la app abra desde ahora, también lo de Dart. Hay que deshacerlo antes de salir a internet:
     * puede que esa wifi no tenga.
     */
    @Synchronized
    fun useWifi(on: Boolean): Boolean {
        wanted = on
        val network = if (on) currentWifi() else null
        if (network == null) release() else bind(network)
        return !on || network != null
    }

    /** La dirección con la que la tele ve al móvil: el número que hay que escribir en ella. No envía nada. */
    fun addressFor(tv: String): String? = runCatching {
        DatagramSocket().use { socket ->
            socket.connect(InetAddress.getByName(tv), TV_PORT)
            socket.localAddress.takeIf { it is Inet4Address && !it.isAnyLocalAddress }?.hostAddress
        }
    }.getOrNull()

    /** Solo hace falta si el móvil está prefiriendo otra red. Con una VPN no se toca: casi ninguna deja que se la salten. */
    private fun bind(network: Network) {
        if (network == connectivity.activeNetwork || hasVpn()) return release()
        bound = connectivity.bindProcessToNetwork(network)
    }

    private fun hasVpn(): Boolean =
        connectivity.activeNetwork?.let(::capabilities)?.hasTransport(NetworkCapabilities.TRANSPORT_VPN) == true

    /** Android 11 falla a veces al preguntar esto. */
    private fun capabilities(network: Network): NetworkCapabilities? =
        runCatching { connectivity.getNetworkCapabilities(network) }.getOrNull()

    private fun release() {
        if (bound) connectivity.bindProcessToNetwork(null)
        bound = false
    }

    @Suppress("DEPRECATION") // Solo hasta que conteste el aviso de arriba.
    private fun currentWifi(): Network? = wifi ?: connectivity.allNetworks.firstOrNull { network ->
        capabilities(network)?.let {
            it.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) && !it.hasTransport(NetworkCapabilities.TRANSPORT_VPN)
        } == true
    }

    /** Las redes de casa en las que está, incluida la wifi que comparta él mismo, que para Android no es una red. */
    private fun homeNetworks(): List<Map<String, Any?>> = runCatching {
        NetworkInterface.getNetworkInterfaces()?.toList().orEmpty()
            .filter { nif -> nif.isUp && !nif.isLoopback && NOT_HOME.none { nif.name.startsWith(it) } }
            .flatMap { it.interfaceAddresses }
            .filter { it.address is Inet4Address && it.address.isSiteLocalAddress }
            .map { mapOf("address" to it.address.hostAddress, "prefix" to it.networkPrefixLength.toInt()) }
    }.getOrDefault(emptyList())

    /** Desde Android 17, falso si el usuario le ha quitado a la app el permiso «Dispositivos cercanos». */
    private fun isAllowed(): Boolean {
        if (Build.VERSION.SDK_INT < ANDROID_17) return true
        if (context.checkSelfPermission(LOCAL_NETWORK) != PackageManager.PERMISSION_GRANTED) return false
        val operation = AppOpsManager.permissionToOp(LOCAL_NETWORK) ?: return true
        val mode = context.getSystemService(AppOpsManager::class.java)
            .checkOpNoThrow(operation, Process.myUid(), context.packageName)
        return mode != AppOpsManager.MODE_IGNORED && mode != AppOpsManager.MODE_ERRORED
    }

    private companion object {
        const val TV_PORT = 8001
        const val ANDROID_17 = 37
        const val LOCAL_NETWORK = "android.permission.ACCESS_LOCAL_NETWORK"

        /** Datos móviles y túneles: sus direcciones privadas son del operador, no de una casa. */
        val NOT_HOME = listOf("rmnet", "ccmni", "pdp", "clat", "v4-", "tun", "ppp", "ipsec", "dummy")
    }
}
