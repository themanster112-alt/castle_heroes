package com.castleheroes.game

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import io.flutter.app.FlutterApplication
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Remembers why the app last crashed, so the owner can read (and send) the
 * reason on the next launch without a computer: Java/Kotlin crashes are
 * written by an uncaught-exception handler installed before any content
 * provider (ads, Firebase) starts; native crashes are read back from the
 * system's exit history (Android 11+).
 */
class CastleApp : FlutterApplication() {
    override fun attachBaseContext(base: Context) {
        super.attachBaseContext(base)
        CrashLog.install(this)
    }
}

object CrashLog {
    private const val FILE = "last_crash.txt"
    private const val PREFS = "crash_log"
    private const val SEEN = "seen_exit"

    fun install(context: Context) {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                val trace = StringWriter().also { error.printStackTrace(PrintWriter(it)) }
                File(context.filesDir, FILE).writeText(header(context) +
                    "Thread: ${thread.name}\n\n$trace")
            } catch (_: Throwable) {
            }
            previous?.uncaughtException(thread, error)
        }
    }

    /** The report of a crash not shown yet, or null. */
    fun pending(context: Context): String? {
        val file = File(context.filesDir, FILE)
        val saved = try { if (file.exists()) file.readText() else null } catch (_: Throwable) { null }
        if (saved != null) {
            markExitsSeen(context)
            return saved
        }
        return nativeCrash(context)
    }

    fun clear(context: Context) {
        try { File(context.filesDir, FILE).delete() } catch (_: Throwable) {}
        markExitsSeen(context)
    }

    private fun header(context: Context): String {
        val version = try {
            context.packageManager.getPackageInfo(context.packageName, 0).versionName
        } catch (_: Throwable) { "?" }
        val time = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date())
        return "Castle Heroes $version • Android ${Build.VERSION.RELEASE} (SDK ${Build.VERSION.SDK_INT})" +
            " • ${Build.MANUFACTURER} ${Build.MODEL} • $time\n"
    }

    private fun exits(context: Context): List<ApplicationExitInfo> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return emptyList()
        return try {
            val manager = context.getSystemService(ActivityManager::class.java)
            manager.getHistoricalProcessExitReasons(context.packageName, 0, 5)
        } catch (_: Throwable) { emptyList() }
    }

    private fun markExitsSeen(context: Context) {
        val latest = exits(context).maxOfOrNull { it.timestamp } ?: return
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putLong(SEEN, latest).apply()
    }

    private fun nativeCrash(context: Context): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        val seen = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getLong(SEEN, 0)
        val crash = exits(context).firstOrNull {
            it.timestamp > seen && (it.reason == ApplicationExitInfo.REASON_CRASH_NATIVE ||
                it.reason == ApplicationExitInfo.REASON_CRASH ||
                it.reason == ApplicationExitInfo.REASON_ANR ||
                it.reason == ApplicationExitInfo.REASON_INITIALIZATION_FAILURE)
        } ?: return null
        val kind = when (crash.reason) {
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "native crash"
            ApplicationExitInfo.REASON_ANR -> "not responding (ANR)"
            ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "initialization failure"
            else -> "crash"
        }
        val time = SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.US).format(Date(crash.timestamp))
        val details = StringBuilder()
        // Native crashes carry a binary tombstone; keep its readable lines
        // (signal, abort message, backtrace frames).
        try {
            crash.traceInputStream?.use { input ->
                val bytes = input.readBytes()
                val text = StringBuilder()
                val run = StringBuilder()
                for (b in bytes) {
                    val c = b.toInt() and 0xff
                    if (c in 0x20..0x7e) run.append(c.toChar()) else {
                        if (run.length >= 6) text.append(run).append('\n')
                        run.setLength(0)
                    }
                }
                details.append(text.take(6000))
            }
        } catch (_: Throwable) {}
        return header(context) + "Exit: $kind at $time\n" +
            "Description: ${crash.description}\nStatus: ${crash.status}\n\n$details"
    }
}
