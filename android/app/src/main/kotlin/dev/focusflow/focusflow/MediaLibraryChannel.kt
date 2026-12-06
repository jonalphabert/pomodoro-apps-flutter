package dev.focusflow.focusflow

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.database.Cursor
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.OperationCanceledException
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.FileNotFoundException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Narrow, read-only media adapter for the music library (docs/MUSIC_LIBRARY.md).
 *
 * - MediaStore.Audio per concrete external volume (API 29+), legacy
 *   "external" collection below; bounded cursor batches pulled by Dart.
 * - Runtime permission READ_MEDIA_AUDIO (API 33+) / READ_EXTERNAL_STORAGE
 *   (<= 32), requested only on an explicit user action.
 * - ACTION_OPEN_DOCUMENT import with persistable read grants only.
 * - All provider work runs on one background thread; results are posted to
 *   the main thread. Nothing here writes, deletes or copies media, and no
 *   path, URI, file name or metadata is logged.
 */
class MediaLibraryChannel private constructor(
    private val appContext: Context,
    private val messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    /** Host for dialogs and the picker; null while no activity is attached
     * (e.g. the Activity was destroyed while music keeps playing in the
     * audio_service engine). Checks keep working without it. */
    private var activity: Activity? = null

    private class ScanHandle(val cursor: Cursor, val signal: CancellationSignal)

    private val channel = MethodChannel(messenger, CHANNEL)
    private val executor: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val handles = HashMap<Int, ScanHandle>() // executor thread only
    private val nextHandle = AtomicInteger(1)
    private var pendingPermission: MethodChannel.Result? = null
    private var pendingPick: MethodChannel.Result? = null

    /** Outcome of the last request in this process (Android offers no
     * persistent "asked before" signal without extra storage). */
    private var lastDenial: String? = null

    init {
        channel.setMethodCallHandler(this)
    }

    private val resolver: ContentResolver get() = appContext.contentResolver

    private val permission: String
        get() = if (Build.VERSION.SDK_INT >= 33) {
            Manifest.permission.READ_MEDIA_AUDIO
        } else {
            Manifest.permission.READ_EXTERNAL_STORAGE
        }

    private fun hasPermission(): Boolean =
        appContext.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "permissionStatus" -> result.success(permissionStatus())
            "requestPermission" -> requestPermission(result)
            "openAppSettings" -> result.success(openAppSettings())
            "listVolumes" -> background(result) { listVolumes() }
            "openVolume" -> {
                val volume = call.argument<String>("volume")
                if (volume == null) {
                    result.error("invalid", "volume missing", null)
                } else {
                    background(result) { openVolume(volume) }
                }
            }
            "readBatch" -> {
                val handle = call.argument<Int>("handle") ?: -1
                val max = (call.argument<Int>("max") ?: BATCH).coerceIn(1, MAX_BATCH)
                background(result) { readBatch(handle, max) }
            }
            "closeVolume" -> {
                val handle = call.argument<Int>("handle") ?: -1
                background(result) { close(handle); null }
            }
            "pickDocuments" -> pickDocuments(result)
            "check" -> {
                val items = call.argument<List<Map<String, String>>>("items") ?: emptyList()
                background(result) { check(items.take(MAX_CHECK)) }
            }
            else -> result.notImplemented()
        }
    }

    // ------------------------------------------------------------ permission

    private fun permissionStatus(): String =
        if (hasPermission()) "granted" else (lastDenial ?: "notGranted")

    private fun requestPermission(result: MethodChannel.Result) {
        if (hasPermission()) {
            result.success("granted")
            return
        }
        if (pendingPermission != null) {
            result.error("busy", "permission request in progress", null)
            return
        }
        val host = activity
        if (host == null) {
            result.error("unavailable", "no activity attached", null)
            return
        }
        pendingPermission = result
        host.requestPermissions(arrayOf(permission), REQ_PERMISSION)
    }

    /** Forwarded from MainActivity. Returns true when handled. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        if (requestCode != REQ_PERMISSION) return false
        val result = pendingPermission ?: return true
        pendingPermission = null
        val status = when {
            grantResults.isEmpty() -> "notGranted" // request interrupted
            grantResults[0] == PackageManager.PERMISSION_GRANTED -> "granted"
            // No rationale after a denial = the OS will not show the dialog
            // again ("don't ask again" / repeated denial).
            activity?.shouldShowRequestPermissionRationale(permission) == true -> "denied"
            else -> "permanentlyDenied"
        }
        lastDenial = if (status == "granted") null else status
        result.success(status)
        return true
    }

    private fun openAppSettings(): Boolean = try {
        val host = activity
        host?.startActivity(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.fromParts("package", appContext.packageName, null),
            ),
        )
        host != null
    } catch (e: ActivityNotFoundException) {
        false
    }

    // ------------------------------------------------------------ MediaStore

    private fun currentVolumes(): List<String> =
        if (Build.VERSION.SDK_INT >= 29) {
            MediaStore.getExternalVolumeNames(appContext).map { it.lowercase() }.sorted()
        } else {
            listOf(LEGACY_VOLUME)
        }

    private fun listVolumes(): List<String> = currentVolumes()

    private fun openVolume(volume: String): Int {
        if (!hasPermission()) throw ChannelError("denied", "media permission not granted")
        val vol = volume.lowercase()
        if (vol !in currentVolumes()) throw ChannelError("unavailable", "volume not attached")
        if (handles.size >= MAX_HANDLES) throw ChannelError("busy", "too many open scans")
        val collection = if (Build.VERSION.SDK_INT >= 29) {
            MediaStore.Audio.Media.getContentUri(vol)
        } else {
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        }
        val signal = CancellationSignal()
        val cursor = try {
            resolver.query(collection, PROJECTION, SELECTION, SELECTION_ARGS, "${MediaStore.Audio.Media._ID} ASC", signal)
        } catch (e: SecurityException) {
            throw ChannelError("denied", "provider refused access")
        } catch (e: IllegalArgumentException) {
            throw ChannelError("unavailable", "volume not available")
        } catch (e: OperationCanceledException) {
            throw ChannelError("cancelled", "query cancelled")
        } ?: throw ChannelError("unavailable", "provider returned no cursor")
        val id = nextHandle.getAndIncrement()
        handles[id] = ScanHandle(cursor, signal)
        return id
    }

    private fun readBatch(handle: Int, max: Int): Map<String, Any> {
        val h = handles[handle] ?: throw ChannelError("invalid", "unknown scan handle")
        val c = h.cursor
        val rows = ArrayList<Map<String, Any?>>(max)
        try {
            val idC = c.getColumnIndexOrThrow(MediaStore.Audio.Media._ID)
            val nameC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DISPLAY_NAME)
            val titleC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE)
            val artistC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST)
            val albumC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM)
            val durC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION)
            val mimeC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.MIME_TYPE)
            val sizeC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.SIZE)
            val modC = c.getColumnIndexOrThrow(MediaStore.Audio.Media.DATE_MODIFIED)
            while (rows.size < max && c.moveToNext()) {
                if (c.isNull(idC)) continue
                rows.add(
                    mapOf(
                        "id" to c.getLong(idC),
                        "displayName" to c.str(nameC),
                        "title" to c.str(titleC),
                        "artist" to c.str(artistC),
                        "album" to c.str(albumC),
                        "durationMs" to c.longOrNull(durC),
                        "mime" to c.str(mimeC),
                        "size" to c.longOrNull(sizeC),
                        "modifiedSec" to c.longOrNull(modC),
                    ),
                )
            }
            // The loop only stops early when moveToNext() returned false.
            val end = rows.size < max
            if (end) close(handle)
            return mapOf("rows" to rows, "end" to end)
        } catch (e: ChannelError) {
            close(handle)
            throw e
        } catch (e: SecurityException) {
            close(handle)
            throw ChannelError("denied", "access revoked during scan")
        } catch (e: RuntimeException) {
            // StaleDataException, CursorWindow errors, unmount mid-read.
            close(handle)
            throw ChannelError("failed", "cursor failed")
        }
    }

    private fun close(handle: Int) {
        val h = handles.remove(handle) ?: return
        try {
            h.signal.cancel()
        } catch (_: RuntimeException) {
        }
        try {
            h.cursor.close()
        } catch (_: RuntimeException) {
        }
    }

    // ------------------------------------------------------------ SAF import

    private fun pickDocuments(result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.error("busy", "picker already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "audio/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
        }
        val host = activity
        if (host == null) {
            result.error("unavailable", "no activity attached", null)
            return
        }
        pendingPick = result
        try {
            host.startActivityForResult(intent, REQ_OPEN_DOCUMENTS)
        } catch (e: ActivityNotFoundException) {
            pendingPick = null
            result.error("unsupported", "no document picker", null)
        }
    }

    /** Forwarded from MainActivity. Returns true when handled. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQ_OPEN_DOCUMENTS) return false
        val result = pendingPick ?: return true
        pendingPick = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(mapOf("cancelled" to true, "items" to emptyList<Any>(), "skipped" to 0))
            return true
        }
        val uris = ArrayList<Uri>()
        val clip = data.clipData
        if (clip != null) {
            for (i in 0 until clip.itemCount) clip.getItemAt(i).uri?.let { uris.add(it) }
        } else {
            data.data?.let { uris.add(it) }
        }
        val accepted = uris.distinct().take(MAX_IMPORT)
        val skipped = uris.distinct().size - accepted.size
        executor.execute {
            val items = accepted.map { importOne(it) }
            main.post {
                result.success(mapOf("cancelled" to false, "items" to items, "skipped" to skipped))
            }
        }
        return true
    }

    private fun importOne(uri: Uri): Map<String, Any?> {
        try {
            if (uri.scheme != ContentResolver.SCHEME_CONTENT) return status("failed")
            val isDoc = DocumentsContract.isDocumentUri(appContext, uri)
            var name: String? = null
            var size: Long? = null
            var modified: Long? = null
            var flags = 0
            var docMime: String? = null
            val projection = if (isDoc) {
                arrayOf(
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                    DocumentsContract.Document.COLUMN_SIZE,
                    DocumentsContract.Document.COLUMN_LAST_MODIFIED,
                    DocumentsContract.Document.COLUMN_FLAGS,
                    DocumentsContract.Document.COLUMN_MIME_TYPE,
                )
            } else {
                arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE)
            }
            resolver.query(uri, projection, null, null, null)?.use { c ->
                if (!c.moveToFirst()) return status("unavailable")
                name = c.str(0)
                size = c.longOrNull(1)
                if (isDoc) {
                    modified = c.longOrNull(2)
                    flags = c.longOrNull(3)?.toInt() ?: 0
                    docMime = c.str(4)
                }
            } ?: return status("unavailable")
            if (flags and DocumentsContract.Document.FLAG_VIRTUAL_DOCUMENT != 0) {
                return status("unavailable") // cloud/virtual: not opened offline
            }
            val mime = (resolver.getType(uri) ?: docMime)?.lowercase()
            if (!isMp3Candidate(mime, name)) return status("notMp3")

            // Durable access: only the persistable grant the provider offers.
            try {
                resolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            } catch (e: SecurityException) {
                return status("noDurableAccess")
            }
            if (!hasPersistedRead(uri)) return status("noDurableAccess")

            val key = if (isDoc) {
                "${uri.authority}/${DocumentsContract.getDocumentId(uri)}"
            } else {
                uri.buildUpon().fragment(null).build().toString()
            }
            if (key.length > MAX_KEY) return status("failed")

            var title: String? = null
            var artist: String? = null
            var album: String? = null
            var duration: Long? = null
            // Read tags only from on-device providers: opening a cloud
            // document could start a download.
            if (uri.authority in LOCAL_AUTHORITIES) {
                val r = MediaMetadataRetriever()
                try {
                    r.setDataSource(appContext, uri)
                    title = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_TITLE)?.take(MAX_TEXT)
                    artist = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ARTIST)?.take(MAX_TEXT)
                    album = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_ALBUM)?.take(MAX_TEXT)
                    duration = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull()
                } catch (_: RuntimeException) {
                    // Unreadable tags are not proof of a corrupt MP3 (Phase 6 decodes).
                } finally {
                    try {
                        r.release()
                    } catch (_: Exception) {
                    }
                }
            }
            return mapOf(
                "status" to "ok",
                "key" to key,
                "locator" to uri.toString(),
                "displayName" to name?.take(MAX_TEXT),
                "title" to title,
                "artist" to artist,
                "album" to album,
                "durationMs" to duration,
                "mime" to mime,
                "size" to size,
                "modifiedMs" to modified,
            )
        } catch (e: SecurityException) {
            return status("noDurableAccess")
        } catch (e: RuntimeException) {
            return status("failed")
        }
    }

    private fun hasPersistedRead(uri: Uri): Boolean =
        resolver.persistedUriPermissions.any { it.uri == uri && it.isReadPermission }

    private fun status(s: String): Map<String, Any?> = mapOf("status" to s)

    // ------------------------------------------------------------ checks

    private fun check(items: List<Map<String, String>>): List<String> {
        val permitted = hasPermission()
        val persisted = resolver.persistedUriPermissions
            .filter { it.isReadPermission }
            .map { it.uri }
            .toSet()
        return items.map { item ->
            val locator = item["locator"]
            val uri = if (locator != null && locator.startsWith("content://")) Uri.parse(locator) else null
            when {
                uri == null -> "corrupt"
                item["kind"] == "mediastore" -> if (!permitted) "denied" else checkMediaStore(uri)
                item["kind"] == "saf" -> if (uri !in persisted) "denied" else checkDocument(uri)
                else -> "unavailable"
            }
        }
    }

    private fun checkMediaStore(uri: Uri): String = try {
        resolver.query(uri, arrayOf(MediaStore.Audio.Media._ID), null, null, null)?.use { c ->
            if (c.moveToFirst()) "available" else "missing"
        } ?: "unavailable"
    } catch (e: SecurityException) {
        "denied"
    } catch (e: RuntimeException) {
        "unavailable" // e.g. volume detached
    }

    private fun checkDocument(uri: Uri): String = try {
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) "available" else "missing"
        } ?: "unavailable"
    } catch (e: SecurityException) {
        "denied"
    } catch (e: RuntimeException) {
        if (e.cause is FileNotFoundException) "missing" else "unavailable"
    }

    // ------------------------------------------------------------ plumbing

    private class ChannelError(val code: String, message: String) : Exception(message)

    private fun background(result: MethodChannel.Result, work: () -> Any?) {
        executor.execute {
            try {
                val value = work()
                main.post { result.success(value) }
            } catch (e: ChannelError) {
                main.post { result.error(e.code, e.message, null) }
            } catch (e: SecurityException) {
                main.post { result.error("denied", "access denied", null) }
            } catch (e: Exception) {
                main.post { result.error("failed", e.javaClass.simpleName, null) }
            }
        }
    }

    /** Activity gone: cancel its pending dialogs, keep the channel (the
     * Flutter engine may live on in the media service). */
    private fun detachActivity() {
        pendingPermission?.error("cancelled", "activity destroyed", null)
        pendingPick?.error("cancelled", "activity destroyed", null)
        pendingPermission = null
        pendingPick = null
        activity = null
    }

    private fun dispose() {
        detachActivity()
        channel.setMethodCallHandler(null)
        executor.execute { handles.keys.toList().forEach { close(it) } }
        executor.shutdown()
    }

    private fun Cursor.str(i: Int): String? =
        if (i < 0 || isNull(i)) null else getString(i)?.take(MAX_TEXT)

    private fun Cursor.longOrNull(i: Int): Long? =
        if (i < 0 || isNull(i)) null else getLong(i)

    companion object {
        private var shared: MediaLibraryChannel? = null

        /** One channel per Flutter engine. With audio_service the engine is
         * cached and outlives the Activity, so a recreated Activity re-attaches
         * to the same channel instead of creating a second handler. */
        fun attach(activity: Activity, messenger: BinaryMessenger): MediaLibraryChannel {
            val current = shared
            if (current != null && current.messenger === messenger) {
                current.activity = activity
                return current
            }
            current?.dispose()
            return MediaLibraryChannel(activity.applicationContext, messenger).also {
                it.activity = activity
                shared = it
            }
        }

        fun detach(activity: Activity) {
            val current = shared ?: return
            if (current.activity === activity) current.detachActivity()
        }

        const val CHANNEL = "focusflow/media"
        private const val REQ_PERMISSION = 7301
        private const val REQ_OPEN_DOCUMENTS = 7302
        private const val LEGACY_VOLUME = "external"
        private const val BATCH = 250
        private const val MAX_BATCH = 500
        private const val MAX_HANDLES = 4
        private const val MAX_IMPORT = 200
        private const val MAX_CHECK = 200
        private const val MAX_TEXT = 1024
        private const val MAX_KEY = 1024

        private val MP3_MIME = setOf(
            "audio/mpeg", "audio/mp3", "audio/mpeg3", "audio/x-mpeg", "audio/x-mp3", "audio/x-mpeg-3",
        )
        private val GENERIC_MIME = setOf("", "application/octet-stream", "audio/*", "audio/unknown")

        private val LOCAL_AUTHORITIES = setOf(
            "com.android.externalstorage.documents",
            "com.android.providers.downloads.documents",
            "com.android.providers.media.documents",
            "media",
        )

        private val PROJECTION = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.DISPLAY_NAME,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.MIME_TYPE,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.DATE_MODIFIED,
        )

        // Same MP3 candidate rule as Dart TrackMetadata.isMp3Candidate (Dart
        // re-validates every row). IS_MUSIC alone is not trusted: valid MP3s
        // can be indexed as other categories; only ringtone/notification/
        // alarm sounds that are not music are left out.
        private val SELECTION =
            "(${MediaStore.Audio.Media.MIME_TYPE} IN (?,?,?,?,?,?) OR " +
                "(${MediaStore.Audio.Media.DISPLAY_NAME} LIKE ? AND " +
                "(${MediaStore.Audio.Media.MIME_TYPE} IS NULL OR ${MediaStore.Audio.Media.MIME_TYPE} IN (?,?,?,?)))) AND " +
                "(${MediaStore.Audio.Media.IS_MUSIC} != 0 OR " +
                "(${MediaStore.Audio.Media.IS_RINGTONE} = 0 AND ${MediaStore.Audio.Media.IS_NOTIFICATION} = 0 AND " +
                "${MediaStore.Audio.Media.IS_ALARM} = 0))"

        private val SELECTION_ARGS = arrayOf(
            "audio/mpeg", "audio/mp3", "audio/mpeg3", "audio/x-mpeg", "audio/x-mp3", "audio/x-mpeg-3",
            "%.mp3",
            "", "application/octet-stream", "audio/*", "audio/unknown",
        )

        private fun isMp3Candidate(mime: String?, name: String?): Boolean {
            val m = (mime ?: "").trim().lowercase()
            if (m in MP3_MIME) return true
            val mp3Name = (name ?: "").trim().lowercase().endsWith(".mp3")
            return mp3Name && m in GENERIC_MIME
        }
    }
}
