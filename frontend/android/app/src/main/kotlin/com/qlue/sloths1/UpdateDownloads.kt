package com.qlue.sloths1

import android.app.DownloadManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.net.Uri
import android.os.Build
import android.os.ParcelFileDescriptor
import java.io.File
import java.io.FileNotFoundException
import java.security.MessageDigest

/** One device-wide update, retained by Android independently of the Flutter activity. */
internal class UpdateDownloads(private val context: Context) {
    companion object {
        val lock = Any()
    }
    private val manager = context.getSystemService(DownloadManager::class.java)
    private val prefs = context.getSharedPreferences("qlue_update", Context.MODE_PRIVATE)

    fun status(): Map<String, Any>? {
        clearInstalled()
        val id = prefs.getLong("id", -1)
        val version = prefs.getString("version", null) ?: return null
        val size = prefs.getLong("size", 0)
        return manager.query(DownloadManager.Query().setFilterById(id))?.use { cursor ->
            if (!cursor.moveToFirst()) return@use null
            val state = when (cursor.getInt(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))) {
                DownloadManager.STATUS_SUCCESSFUL -> "ready"
                DownloadManager.STATUS_FAILED -> "failed"
                DownloadManager.STATUS_PAUSED -> "paused"
                else -> "downloading"
            }
            val received = cursor.getLong(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_BYTES_DOWNLOADED_SO_FAR))
            val total = cursor.getLong(cursor.getColumnIndexOrThrow(DownloadManager.COLUMN_TOTAL_SIZE_BYTES))
            mapOf("version" to version, "state" to state, "received" to received.coerceAtLeast(0),
                "total" to if (total > 0) total else size)
        } ?: mapOf("version" to version, "state" to "failed", "received" to 0L, "total" to size)
    }

    fun start(url: String, version: String, size: Long, digest: String?): Map<String, Any> {
        val current = status()
        if (current != null && current["state"] != "failed") return current

        val parts = version.split('.')
        val versionCode = parts.map { it.toLongOrNull() ?: -1 }
        require(versionCode.size == 3 && versionCode[0] in 0..210_000 &&
            versionCode[1] in 0..99 && versionCode[2] in 0..99)
        val target = versionCode[0] * 10000 + versionCode[1] * 100 + versionCode[2]
        require(target > currentVersionCode() && size >= 0)
        val uri = Uri.parse(url)
        require(uri.scheme == "https" && uri.host == "github.com" && uri.port == -1 &&
            uri.userInfo == null && uri.pathSegments ==
            listOf("MouliSaiDeep", "Qlue-v2", "releases", "download", "v$version", "Qlue.apk"))
        require(digest == null || digest.matches(Regex("[a-f0-9]{64}")))

        removeCachedDownload()
        // Leaving the destination unset uses Android's own download cache.
        val id = manager.enqueue(DownloadManager.Request(uri)
            .setTitle("Qlue $version")
            .setMimeType("application/vnd.android.package-archive")
            .setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE))
        if (!prefs.edit().putLong("id", id).putString("version", version).putLong("target", target)
                .putLong("size", size).putString("digest", digest).commit()) {
            manager.remove(id)
            error("Could not save the update download.")
        }
        return mapOf("version" to version, "state" to "downloading", "received" to 0L, "total" to size)
    }

    fun prepareInstall(): String {
        check(status()?.get("state") == "ready") { "The update is not ready to install." }
        val id = prefs.getLong("id", -1)
        val apk = cacheFile(id)
        // The system cache is accessed through DownloadManager. Stage a private
        // copy for the existing installer integration, then validate its identity.
        if (!apk.isFile) {
            val partial = File(apk.parentFile, "${apk.name}.part")
            try {
                val descriptor = manager.openDownloadedFile(id)
                ParcelFileDescriptor.AutoCloseInputStream(descriptor).use { input ->
                    partial.outputStream().use { output -> input.copyTo(output) }
                }
                check(partial.renameTo(apk)) { "Could not stage the cached update." }
            } catch (error: FileNotFoundException) {
                // The system can reclaim its cache before the user installs.
                if (manager.getUriForDownloadedFile(id) == null || !cachedFileExists(id)) {
                    removeCachedDownload()
                }
                throw error
            } finally {
                partial.delete()
            }
        }

        val expectedSize = prefs.getLong("size", 0)
        val info = context.packageManager.getPackageArchiveInfo(apk.path, 0)
        val digest = prefs.getString("digest", null)
        if ((expectedSize > 0 && apk.length() != expectedSize) ||
            info == null || info.packageName != context.packageName || info.code() != prefs.getLong("target", -1) ||
            (digest != null && sha256(apk) != digest)) {
            removeCachedDownload()
            error("The downloaded APK does not match the Qlue release.")
        }
        return apk.path
    }

    fun clearInstalled() {
        val target = prefs.getLong("target", -1)
        if (target > 0 && currentVersionCode() >= target) removeCachedDownload()
    }

    private fun cacheFile(id: Long) = File(context.cacheDir, "qlue-update-$id.apk")

    private fun cachedFileExists(id: Long): Boolean = try {
        manager.openDownloadedFile(id).use { true }
    } catch (_: FileNotFoundException) {
        false
    }

    private fun removeCachedDownload() {
        val id = prefs.getLong("id", -1)
        if (id < 0) return
        manager.remove(id)
        val apk = cacheFile(id)
        for (file in listOf(apk, File(apk.parentFile, "${apk.name}.part"))) {
            check(!file.exists() || file.delete()) { "Could not remove the cached update." }
        }
        prefs.edit().clear().commit()
    }

    private fun currentVersionCode(): Long =
        context.packageManager.getPackageInfo(context.packageName, 0).code()

    @Suppress("DEPRECATION")
    private fun PackageInfo.code(): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) longVersionCode else versionCode.toLong()

    private fun sha256(file: File): String {
        val hash = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            var count = input.read(buffer)
            while (count != -1) {
                hash.update(buffer, 0, count)
                count = input.read(buffer)
            }
        }
        return hash.digest().joinToString("") { "%02x".format(it) }
    }
}

class UpdateInstalledReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) {
            // Status reads also retry cleanup if the OS terminates the receiver.
            try {
                synchronized(UpdateDownloads.lock) {
                    UpdateDownloads(context).clearInstalled()
                }
            } catch (_: Exception) {
                android.util.Log.w("QlueUpdate", "Cache cleanup will retry on launch.")
            }
        }
    }
}
