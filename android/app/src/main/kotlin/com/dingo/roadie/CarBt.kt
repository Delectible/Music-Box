package com.dingo.roadie

import android.annotation.SuppressLint
import android.app.Instrumentation
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothProfile
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.media.session.MediaSessionManager
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.provider.Settings
import android.view.KeyEvent
import java.lang.reflect.Method

/**
 * Car Bluetooth mode's probes and controls. Most need the platform
 * signature (granted only on "test-keys" head units): each one says plainly
 * when it isn't allowed, so the Lab screen shows what this head unit can do.
 */
@SuppressLint("MissingPermission", "PrivateApi", "DiscouragedPrivateApi")
object CarBt {
    private val main = Handler(Looper.getMainLooper())
    private val proxies = mutableMapOf<Int, BluetoothProfile>()

    val profileNames = mapOf(
        2 to "Audio out (A2DP)", 11 to "Audio from phone (A2DP sink)", 12 to "Phone remote (AVRCP)",
        16 to "Calls (hands-free)", 17 to "Contacts (PBAP)", 18 to "Messages (MAP)", 1 to "Headset",
    )

    private val privileged = listOf(
        "android.permission.BLUETOOTH_PRIVILEGED", "android.permission.MEDIA_CONTENT_CONTROL",
        "android.permission.INJECT_EVENTS", "android.permission.WRITE_SECURE_SETTINGS",
        "android.permission.CAPTURE_AUDIO_OUTPUT", "android.permission.INTERACT_ACROSS_USERS",
    )

    fun start(ctx: Context) {
        val adapter = adapter() ?: return
        for (p in profileNames.keys) {
            if (proxies.containsKey(p)) continue
            try {
                adapter.getProfileProxy(ctx, object : BluetoothProfile.ServiceListener {
                    override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) { proxies[profile] = proxy }
                    override fun onServiceDisconnected(profile: Int) { proxies.remove(profile) }
                }, p)
            } catch (e: Throwable) { /* not on this device */ }
        }
    }

    @Suppress("DEPRECATION")
    private fun adapter(): BluetoothAdapter? = try { BluetoothAdapter.getDefaultAdapter() } catch (e: Throwable) { null }

    // ---- What Roadie is allowed --------------------------------------------

    fun privileges(ctx: Context): Map<String, Any?> {
        val pm = ctx.packageManager
        val system = try { pm.checkSignatures("android", ctx.packageName) == PackageManager.SIGNATURE_MATCH } catch (e: Exception) { false }
        return mapOf(
            "systemSigned" to system,
            "granted" to privileged.associate { it.substringAfterLast('.') to (ctx.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED) },
        )
    }

    /** With WRITE_SECURE_SETTINGS: turns on Roadie's own notification access. */
    fun grantListener(ctx: Context): String {
        val comp = ComponentName(ctx, MediaListener::class.java).flattenToString()
        return try {
            val cur = Settings.Secure.getString(ctx.contentResolver, "enabled_notification_listeners") ?: ""
            if (cur.split(':').contains(comp)) return "already on"
            Settings.Secure.putString(ctx.contentResolver, "enabled_notification_listeners", if (cur.isEmpty()) comp else "$cur:$comp")
            Phone.refresh()
            "turned on"
        } catch (e: SecurityException) { "not allowed" } catch (e: Throwable) { "failed: ${e.message}" }
    }

    /** Media sessions without notification access (MEDIA_CONTENT_CONTROL). */
    fun sessionsDirect(ctx: Context): String = try {
        val list = ctx.getSystemService(MediaSessionManager::class.java).getActiveSessions(null)
        if (list.isEmpty()) "allowed; none active" else "allowed: " + list.joinToString { it.packageName }
    } catch (e: SecurityException) { "not allowed" } catch (e: Throwable) { "failed: ${e.message}" }

    // ---- Devices -----------------------------------------------------------

    fun devices(): Map<String, Any?> {
        val a = adapter() ?: return mapOf("adapter" to false)
        val list = try { a.bondedDevices?.toList() ?: emptyList() } catch (e: SecurityException) { emptyList<BluetoothDevice>() }
        return mapOf(
            "adapter" to true,
            "on" to (try { a.isEnabled } catch (e: Throwable) { false }),
            "name" to (try { a.name } catch (e: Throwable) { null }),
            "profiles" to proxies.keys.map { profileNames[it] ?: "$it" },
            "devices" to list.map { d ->
                mapOf(
                    "name" to (try { d.name } catch (e: Throwable) { null } ?: d.address),
                    "address" to d.address,
                    "states" to proxies.mapNotNull { (p, proxy) ->
                        val st = try { proxy.getConnectionState(d) } catch (e: Throwable) { -1 }
                        if (st == BluetoothProfile.STATE_CONNECTED || st == BluetoothProfile.STATE_CONNECTING) {
                            (profileNames[p] ?: "$p") + if (st == BluetoothProfile.STATE_CONNECTING) " (connecting)" else ""
                        } else null
                    },
                )
            },
        )
    }

    /** Connects or disconnects [address] on every phone-side profile this device has. */
    fun connect(address: String, on: Boolean): String {
        val a = adapter() ?: return "no Bluetooth"
        val d = try { a.getRemoteDevice(address) } catch (e: Throwable) { return "bad address" }
        val results = mutableListOf<String>()
        for (p in listOf(11, 12, 16, 17, 18, 2, 1)) {
            val proxy = proxies[p] ?: continue
            results += (profileNames[p] ?: "$p") + ": " + try {
                val m = proxy.javaClass.getMethod(if (on) "connect" else "disconnect", BluetoothDevice::class.java)
                if (m.invoke(proxy, d) == true) "ok" else "refused"
            } catch (e: java.lang.reflect.InvocationTargetException) {
                if (e.targetException is SecurityException) "not allowed" else "failed"
            } catch (e: NoSuchMethodException) { "not offered" } catch (e: Throwable) { "failed" }
        }
        return if (results.isEmpty()) "no profiles available" else results.joinToString("; ")
    }

    fun setAdapter(on: Boolean): String = try {
        val a = adapter() ?: return "no Bluetooth"
        @Suppress("DEPRECATION")
        if (if (on) a.enable() else a.disable()) "ok" else "refused"
    } catch (e: SecurityException) { "not allowed" }

    // ---- Controls ----------------------------------------------------------

    /** The phone remote (AVRCP) pass-through: what a car's own buttons send. */
    fun avrcp(action: String): String {
        val code = when (action) {
            "play" -> 0x44; "pause" -> 0x46; "stop" -> 0x45; "next" -> 0x4B; "previous" -> 0x4C
            "toggle" -> 0x44
            else -> return "unknown"
        }
        val proxy = proxies[12] ?: return "phone remote not available"
        val d = try { proxy.connectedDevices.firstOrNull() } catch (e: Throwable) { null } ?: return "no phone connected to it"
        return try {
            val m = proxy.javaClass.getMethod("sendPassThroughCmd", BluetoothDevice::class.java, Int::class.java, Int::class.java)
            m.invoke(proxy, d, code, 0)
            m.invoke(proxy, d, code, 1)
            "sent"
        } catch (e: NoSuchMethodException) { "not offered" } catch (e: java.lang.reflect.InvocationTargetException) {
            if (e.targetException is SecurityException) "not allowed" else "failed: ${e.targetException}"
        } catch (e: Throwable) { "failed: $e" }
    }

    /** A key press as if from a keyboard or steering wheel (INJECT_EVENTS). */
    fun inject(action: String): String {
        val code = keyCode(action) ?: return "unknown"
        return try {
            val t = Thread { try { Instrumentation().sendKeyDownUpSync(code) } catch (e: Throwable) { lastInject = e.javaClass.simpleName } }
            lastInject = null
            t.start(); t.join(1500)
            lastInject?.let { if (it == "SecurityException") "not allowed" else "failed: $it" } ?: "sent"
        } catch (e: Throwable) { "failed: $e" }
    }
    private var lastInject: String? = null

    fun keyCode(action: String) = when (action) {
        "play" -> KeyEvent.KEYCODE_MEDIA_PLAY; "pause" -> KeyEvent.KEYCODE_MEDIA_PAUSE
        "toggle" -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE; "next" -> KeyEvent.KEYCODE_MEDIA_NEXT
        "previous" -> KeyEvent.KEYCODE_MEDIA_PREVIOUS; "stop" -> KeyEvent.KEYCODE_MEDIA_STOP
        else -> null
    }

    /** Any broadcast, for trying names the scan found. */
    fun broadcast(ctx: Context, action: String, extras: Map<String, String>): String = try {
        val i = Intent(action)
        for ((k, v) in extras) {
            when {
                v.toIntOrNull() != null -> i.putExtra(k, v.toInt())
                v == "true" || v == "false" -> i.putExtra(k, v.toBoolean())
                else -> i.putExtra(k, v)
            }
        }
        ctx.sendBroadcast(i)
        "sent"
    } catch (e: Throwable) { "failed: $e" }

    // ---- Services of the Bluetooth app (binder explorer) ---------------------

    private val bound = mutableMapOf<String, Pair<ServiceConnection, Any?>>()
    private val bindState = mutableMapOf<String, String>()

    /** Services of the head unit's Bluetooth / MCU apps, with their interfaces. */
    fun services(ctx: Context): List<Map<String, Any?>> {
        val pm = ctx.packageManager
        val words = listOf("microntek", "mtc", "hct", "bluetooth", ".bt", "syu", "fyt")
        @Suppress("DEPRECATION")
        val pkgs = pm.getInstalledPackages(PackageManager.GET_SERVICES).filter { p ->
            p.packageName != ctx.packageName && words.any { p.packageName.lowercase().contains(it) } && !p.services.isNullOrEmpty()
        }
        return pkgs.flatMap { p ->
            val stubs = HeadUnitScan.stubs(p.applicationInfo?.sourceDir)
            p.services!!.map { s ->
                val key = "${p.packageName}/${s.name}"
                mapOf(
                    "key" to key,
                    "app" to p.packageName,
                    "service" to s.name,
                    "exported" to s.exported,
                    "permission" to s.permission,
                    "interfaces" to stubs,
                    "state" to (bindState[key] ?: "not connected"),
                    "methods" to bound[key]?.second?.let { methods(it) },
                )
            }
        }
    }

    fun bind(ctx: Context, app: String, service: String, iface: String?, done: (String) -> Unit) {
        val key = "$app/$service"
        bound.remove(key)?.let { try { ctx.unbindService(it.first) } catch (e: Throwable) {} }
        val conn = object : ServiceConnection {
            override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
                val obj = try { asInterface(ctx, app, iface, binder) } catch (e: Throwable) { null }
                bound[key] = this to (obj ?: binder)
                bindState[key] = if (obj != null) "connected as ${iface?.substringAfterLast('.')}" else "connected (raw: ${binder?.interfaceDescriptor})"
                main.post { done(bindState[key]!!) }
            }
            override fun onServiceDisconnected(name: ComponentName?) { bindState[key] = "lost"; bound.remove(key) }
        }
        val ok = try {
            ctx.bindService(Intent().setComponent(ComponentName(app, service)), conn, Context.BIND_AUTO_CREATE)
        } catch (e: SecurityException) { bindState[key] = "not allowed"; done("not allowed"); return } catch (e: Throwable) { false }
        if (!ok) { bindState[key] = "refused"; done("refused") } else bindState[key] = "connecting"
    }

    /** The service's interface object, built with the Bluetooth app's own code. */
    private fun asInterface(ctx: Context, app: String, iface: String?, binder: IBinder?): Any? {
        val descriptor = iface ?: binder?.interfaceDescriptor ?: return null
        val pc = ctx.createPackageContext(app, Context.CONTEXT_INCLUDE_CODE or Context.CONTEXT_IGNORE_SECURITY)
        val stub = pc.classLoader.loadClass("$descriptor\$Stub")
        return stub.getMethod("asInterface", IBinder::class.java).invoke(null, binder)
    }

    private fun interfaceMethods(obj: Any): List<Method> =
        obj.javaClass.interfaces.flatMap { it.declaredMethods.toList() }.filter { it.name != "asBinder" }.sortedBy { it.name }

    private fun methods(obj: Any): List<String> = if (obj is IBinder) emptyList() else interfaceMethods(obj).map { m ->
        "${m.name}(${m.parameterTypes.joinToString { it.simpleName }}) → ${m.returnType.simpleName}"
    }

    /** Calls one method of a connected service; [args] are parsed to the parameter types. */
    fun call(key: String, name: String, args: List<String>): String {
        val obj = bound[key]?.second ?: return "not connected"
        if (obj is IBinder) return "no interface to call"
        val m = interfaceMethods(obj).firstOrNull { it.name == name && it.parameterTypes.size == args.size }
            ?: return "no $name with ${args.size} arguments"
        return try {
            val parsed: List<Any> = m.parameterTypes.mapIndexed<Class<*>, Any> { i, t ->
                val a = args[i]
                when (t) {
                    Int::class.java -> a.toInt(); Long::class.java -> a.toLong(); Boolean::class.java -> a.toBoolean()
                    Byte::class.java -> a.toInt().toByte(); Float::class.java -> a.toFloat(); Double::class.java -> a.toDouble()
                    else -> a
                }
            }
            val r = m.invoke(obj, *parsed.toTypedArray())
            when (r) {
                null -> if (m.returnType == Void.TYPE) "done" else "null"
                is Array<*> -> r.joinToString(prefix = "[", postfix = "]")
                is ByteArray -> r.joinToString(" ") { "%02x".format(it) }
                else -> r.toString()
            }.take(2000)
        } catch (e: java.lang.reflect.InvocationTargetException) {
            "error: ${e.targetException}"
        } catch (e: Throwable) { "error: $e" }
    }

    /** Zero-argument methods of a connected service (for finding its controls). */
    fun zeroArgMethods(key: String): List<String> {
        val obj = bound[key]?.second ?: return emptyList()
        if (obj is IBinder) return emptyList()
        return interfaceMethods(obj).filter { it.parameterTypes.isEmpty() }.map { it.name }.distinct()
    }

    fun isBound(key: String) = bound[key]?.second?.let { it !is IBinder } == true

    /** Names of connected services' methods that look like controls, by action. */
    fun serviceControl(action: String, method: String): String {
        val (key, name) = method.split('#', limit = 2).let { it[0] to (it.getOrNull(1) ?: return "bad") }
        return call(key, name, emptyList())
    }

    /** Opens one of the Bluetooth app's screens (pairing, devices) without leaving to its launcher. */
    fun screens(ctx: Context): List<Map<String, String>> {
        val pm = ctx.packageManager
        @Suppress("DEPRECATION")
        return pm.getInstalledPackages(PackageManager.GET_ACTIVITIES).filter { p ->
            listOf("microntek", "mtc", "bluetooth", ".bt").any { p.packageName.lowercase().contains(it) } && p.packageName != ctx.packageName
        }.flatMap { p ->
            (p.activities ?: emptyArray()).filter { it.exported }.map {
                mapOf("app" to p.packageName, "activity" to it.name, "label" to (it.loadLabel(pm)?.toString() ?: it.name))
            }
        }
    }

    fun open(ctx: Context, app: String, activity: String): String = try {
        ctx.startActivity(Intent().setComponent(ComponentName(app, activity)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        "opened"
    } catch (e: Throwable) { "failed: ${e.javaClass.simpleName}" }
}

/**
 * Finds the head unit's own Bluetooth music controls: connects to the
 * services of its Bluetooth apps and looks for methods named like play,
 * pause, next and previous (the MTC Bluetooth app doesn't take media keys
 * from other apps; keys go to Roadie's own player instead).
 */
object MtcControl {
    private val names = mapOf(
        "toggle" to Regex("(?i)^(av|bt|a2dp|music)?(play_?pause|pause_?play|toggle|playorpause)(music)?$"),
        "play" to Regex("(?i)^(av|bt|a2dp|music)?(play|resume)(music)?$"),
        "pause" to Regex("(?i)^(av|bt|a2dp|music)?pause(music)?$"),
        "next" to Regex("(?i)^(av|bt|a2dp|music)?(play)?(next|next_?track|skip_?next)(music)?$"),
        "previous" to Regex("(?i)^(av|bt|a2dp|music)?(play)?(prev|previous|prev_?track|skip_?prev(ious)?)(music)?$"),
    )
    private val found = mutableMapOf<String, Pair<String, String>>() // action -> service key, method
    private var searched = false
    var report = "not looked yet"; private set

    @Synchronized
    fun search(ctx: Context, again: Boolean = false): String {
        if (searched && !again) return report
        searched = true
        found.clear()
        val lines = mutableListOf<String>()
        val svcs = try { CarBt.services(ctx) } catch (e: Throwable) { emptyList() }
        val btApps = svcs.filter { s ->
            val a = (s["app"] as String).lowercase()
            a.contains("bt") || a.contains("bluetooth")
        }
        for (s in btApps) {
            val key = s["key"] as String
            if (!CarBt.isBound(key)) {
                val latch = java.util.concurrent.CountDownLatch(1)
                Handler(Looper.getMainLooper()).post {
                    CarBt.bind(ctx, s["app"] as String, s["service"] as String, null) { latch.countDown() }
                }
                latch.await(2500, java.util.concurrent.TimeUnit.MILLISECONDS)
            }
            val methods = CarBt.zeroArgMethods(key)
            if (methods.isEmpty()) continue
            for ((action, re) in names) {
                if (found.containsKey(action)) continue
                methods.firstOrNull { re.matches(it) }?.let { found[action] = key to it }
            }
            val hits = methods.filter { m -> names.values.any { it.matches(m) } }
            if (hits.isNotEmpty()) lines += "${key.substringAfterLast('.')}: ${hits.joinToString()}"
        }
        report = if (found.isEmpty()) "no Bluetooth music controls found (${btApps.size} services looked at)"
        else found.entries.joinToString("; ") { (a, v) -> "$a = ${v.first.substringAfterLast('.')}.${v.second}" }
        return report
    }

    /** One button press; "sent" when a method ran. */
    fun send(ctx: Context, action: String): String {
        search(ctx)
        // The head unit may only offer a toggle, or only play and pause.
        val pick = found[action] ?: when (action) {
            "play", "pause" -> found["toggle"]
            "toggle" -> found["play"]
            else -> null
        } ?: return "none for $action"
        val r = CarBt.call(pick.first, pick.second, emptyList())
        return if (r.startsWith("error") || r == "not connected") "${pick.second}: $r" else "${pick.second} sent"
    }
}
