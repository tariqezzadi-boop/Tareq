package com.viorik.app

import android.content.ContentUris
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.core.content.ContextCompat
import com.ryanheise.audioservice.AudioServicePlugin
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.PrintWriter
import java.io.RandomAccessFile
import java.io.StringWriter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Extends FlutterFragmentActivity and delegates provideFlutterEngine to AudioServicePlugin
 * so audio_service, permission_handler, file_picker, and JUCE 8 share one clean engine
 * without Activity/Fragment cast issues on Android 14/15 & Samsung One UI.
 */
class MainActivity : FlutterFragmentActivity() {

    private external fun nativeInitialiseJuce(appContext: Context)

    companion object {
        private const val METHOD_CHANNEL = "com.viorik.app/audio_engine"
        private const val EVENT_CHANNEL = "com.viorik.app/audio_events"
        private const val PERMISSION_REQUEST_CODE = 1001

        private val DIRECT_AUDIO_EXTS = setOf(
            "mp3", "wav", "flac", "ogg", "oga", "aiff", "aif"
        )
        private val TRANSCODE_TO_WAV_EXTS = setOf("3gp", "amr", "webm", "m4a", "aac", "mp4", "opus")

        private val NON_MUSIC_PATH_KEYWORDS = listOf(
            "whatsapp",
            "com.whatsapp",
            "telegram",
            "org.telegram",
            "viber",
            "signal",
            "messenger",
            "voice notes",
            "voicenotes",
            "voice_notes",
            "voice recorder",
            "voicerecorder",
            "sound_recorder",
            "soundrecorder",
            "callrec",
            "call recording",
            "call_recording",
            "call recordings",
            "recordings",
            "/record/",
            "/alarms/",
            "/notifications/",
            "/ringtones/",
            "/system/media/",
            "android/data/",
            ".statuses",
            "/statuses/"
        )

        @Volatile
        private var sharedIoExecutor: ExecutorService? = null

        private fun getIoExecutor(): ExecutorService {
            val current = sharedIoExecutor
            if (current != null && !current.isShutdown && !current.isTerminated) {
                return current
            }
            synchronized(this) {
                val existing = sharedIoExecutor
                if (existing != null && !existing.isShutdown && !existing.isTerminated) {
                    return existing
                }
                val created = Executors.newSingleThreadExecutor()
                sharedIoExecutor = created
                return created
            }
        }

        @Volatile
        private var crashHandlerInstalled = false

        @Volatile
        private var crashFilesDir: File? = null

        private val VOICE_CLIP_NAME_REGEX = Regex(
            """^(ptt-\d+|aud-\d+-wa\d*|vn[-_]\d+|msg[-_]\d+|call[-_]|rec[-_]\d+).*""",
            RegexOption.IGNORE_CASE
        )
    }

    private var eventSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private fun crashReportFile(): File = File(crashFilesDir ?: filesDir, "viorik_last_crash.txt")
    private fun traceFile(): File = File(crashFilesDir ?: filesDir, "viorik_trace.txt")

    private fun installCrashHandler() {
        crashFilesDir = applicationContext.filesDir
        if (crashHandlerInstalled) return
        synchronized(MainActivity::class.java) {
            if (crashHandlerInstalled) return
            crashHandlerInstalled = true
            val previous = Thread.getDefaultUncaughtExceptionHandler()
            Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
                try {
                    val root = crashFilesDir ?: applicationContext.filesDir
                    val tf = File(root, "viorik_trace.txt")
                    val cf = File(root, "viorik_last_crash.txt")
                    val sw = StringWriter()
                    throwable.printStackTrace(PrintWriter(sw))
                    val trace = try {
                        if (tf.exists()) tf.readText().trim() else ""
                    } catch (_: Throwable) {
                        ""
                    }
                    val report = buildString {
                        append("[ANDROID FATAL EXCEPTION]\n")
                        append("Thread: ").append(thread.name).append('\n')
                        append("SDK: ").append(Build.VERSION.SDK_INT)
                            .append(" (").append(Build.MANUFACTURER).append(' ')
                            .append(Build.MODEL).append(")\n")
                        if (trace.isNotEmpty()) {
                            append("Last Stage: ").append(trace).append('\n')
                        }
                        append('\n').append(sw.toString())
                    }
                    cf.writeText(report.take(12_000))
                } catch (_: Throwable) {
                }
                previous?.uncaughtException(thread, throwable)
            }
        }
    }

    private fun writeTraceBreadcrumb(stage: String) {
        try {
            traceFile().writeText(
                "SDK=${Build.VERSION.SDK_INT} ${Build.MANUFACTURER} ${Build.MODEL} | $stage"
            )
        } catch (_: Throwable) {
        }
    }

    private fun appendCrashReport(report: String) {
        try {
            val file = crashReportFile()
            val existing = if (file.exists()) file.readText() else ""
            val combined = if (existing.isNotEmpty()) "$existing\n\n$report" else report
            file.writeText(combined.take(12_000))
        } catch (_: Throwable) {
        }
    }

    private fun consumePreviousCrashReport(): String? {
        try {
            val crashFile = crashReportFile()
            if (crashFile.exists()) {
                val text = crashFile.readText().trim()
                crashFile.delete()
                traceFile().delete()
                if (text.isNotEmpty()) return text
            }
            val tf = traceFile()
            if (tf.exists()) {
                val lastTrace = tf.readText().trim()
                tf.delete()
                // Only report an interrupted trace if the previous run aborted mid-operation
                if (lastTrace.isNotEmpty() && !lastTrace.endsWith("| idle") && !lastTrace.endsWith("| ok")) {
                    return "[INTERRUPTED NATIVE/UI STAGE]\nPrevious session closed abnormally during:\n$lastTrace"
                }
            }
        } catch (_: Throwable) {
        }
        return null
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        return AudioServicePlugin.getFlutterEngine(context)
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    private fun <T> executeIo(
        result: MethodChannel.Result,
        fallback: T,
        block: () -> T
    ) {
        val task = Runnable {
            val value = try {
                block()
            } catch (_: Throwable) {
                fallback
            }
            mainHandler.post {
                try {
                    result.success(value)
                } catch (_: Exception) {}
            }
        }
        try {
            getIoExecutor().execute(task)
        } catch (_: Throwable) {
            mainHandler.post {
                try {
                    result.success(fallback)
                } catch (_: Exception) {}
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        installCrashHandler()
        try {
            System.loadLibrary("viorik_juce_dsp")
            nativeInitialiseJuce(applicationContext)
        } catch (t: Throwable) {
            appendCrashReport("[JUCE_JNI_INIT_ERROR]\n${t.javaClass.name}: ${t.message}")
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            METHOD_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "scanDeviceAudio" -> {
                    val limit = (call.argument<Number>("limit")?.toInt() ?: 50).coerceIn(1, 50)
                    val offset = (call.argument<Number>("offset")?.toInt() ?: 0).coerceAtLeast(0)
                    executeIo(
                        result = result,
                        fallback = mapOf("tracks" to emptyList<Map<String, Any>>(), "hasMore" to false)
                    ) {
                        scanDeviceAudio(limit = limit, offset = offset)
                    }
                }
                "resolvePlayablePath" -> {
                    val uriStr = call.argument<String>("uri") ?: ""
                    executeIo(result = result, fallback = uriStr) {
                        resolvePlayableFile(uriStr)
                    }
                }
                "clearAudioCache" -> {
                    executeIo(result = result, fallback = false) {
                        clearAudioCache()
                    }
                }
                "getAudioCacheStats" -> {
                    executeIo(
                        result = result,
                        fallback = mapOf("cacheBytes" to 0L, "cachedFiles" to 0)
                    ) {
                        getAudioCacheStats()
                    }
                }
                "writeBreadcrumb" -> {
                    val stage = call.argument<String>("stage") ?: ""
                    if (stage.isNotEmpty()) {
                        writeTraceBreadcrumb(stage)
                    }
                    result.success(true)
                }
                "recordCrashReport" -> {
                    val report = call.argument<String>("report") ?: ""
                    if (report.isNotEmpty()) {
                        appendCrashReport(report)
                    }
                    result.success(true)
                }
                "consumePreviousCrashReport" -> {
                    executeIo(result = result, fallback = null) {
                        consumePreviousCrashReport()
                    }
                }
                "resolveNotificationIcon" -> {
                    result.success(resolveNotificationIcon())
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EVENT_CHANNEL
        ).setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                eventSink = events
            }

            override fun onCancel(arguments: Any?) {
                eventSink = null
            }
        })
    }

    private fun resolveNotificationIcon(): String {
        val staticDrawableId = R.drawable.ic_stat_viorik
        val staticLauncherId = R.mipmap.ic_launcher
        val drawableId = resources.getIdentifier("ic_stat_viorik", "drawable", packageName)
        val candidateDrawableId = if (drawableId != 0) drawableId else staticDrawableId
        if (candidateDrawableId != 0) {
            try {
                val loaded = ContextCompat.getDrawable(this, candidateDrawableId)
                if (loaded != null) {
                    return "drawable/ic_stat_viorik"
                }
            } catch (_: Throwable) {}
        }
        val mipmapId = resources.getIdentifier("ic_launcher", "mipmap", packageName)
        if ((mipmapId != 0 || staticLauncherId != 0)) {
            return "mipmap/ic_launcher"
        }
        return "drawable/ic_stat_viorik"
    }

    /**
     * Ensures JUCE 8 receives a directly readable local file path:
     * MP3/WAV/FLAC/OGG/AIFF files with POSIX permissions pass straight through,
     * while M4A/AAC/MP4/OPUS/3GP/AMR/WEBM and scoped `content://` URIs decode/stream into cacheDir.
     */
    private fun resolvePlayableFile(rawUri: String): String {
        val clean = rawUri.trim()
        if (clean.isEmpty()) return ""

        if (!clean.startsWith("content://") && !clean.startsWith("file://")) {
            val f = File(clean)
            if (f.exists() && f.canRead()) {
                val ext = f.extension.lowercase()
                if (DIRECT_AUDIO_EXTS.contains(ext) || ext.isEmpty()) {
                    return f.absolutePath
                }
                if (TRANSCODE_TO_WAV_EXTS.contains(ext)) {
                    return decodeToCachedWav(sourcePath = f.absolutePath, contentUri = null, key = clean)
                        ?: f.absolutePath
                }
                return f.absolutePath
            }
            return clean
        }

        val parsed = try {
            Uri.parse(clean)
        } catch (_: Exception) {
            return clean
        }

        if (clean.startsWith("file://")) {
            val filePath = parsed.path ?: ""
            if (filePath.isNotEmpty()) {
                return resolvePlayableFile(filePath)
            }
            return clean
        }

        val mime = try {
            contentResolver.getType(parsed)?.lowercase() ?: ""
        } catch (_: Exception) {
            ""
        }
        val directExt = when {
            mime.contains("mpeg") || mime.contains("mp3") -> "mp3"
            mime.contains("flac") -> "flac"
            mime.contains("wav") -> "wav"
            mime.contains("ogg") -> "ogg"
            else -> null
        }

        if (directExt != null) {
            val keyHash = clean.hashCode().toUInt().toString(16)
            val cached = File(cacheDir, "viorik_src_$keyHash.$directExt")
            if (cached.exists() && cached.length() > 0L) {
                return cached.absolutePath
            }
            val tmp = File(cacheDir, "viorik_src_$keyHash.tmp")
            try {
                contentResolver.openInputStream(parsed)?.use { input ->
                    FileOutputStream(tmp).use { output ->
                        input.copyTo(output, bufferSize = 32_768)
                    }
                }
                if (tmp.exists() && tmp.length() > 0L) {
                    if (tmp.renameTo(cached) || (cached.exists() && cached.length() > 0L)) {
                        return cached.absolutePath
                    }
                    return tmp.absolutePath
                }
            } catch (_: Throwable) {
                tmp.delete()
            }
        }

        if (parsed.scheme == "content") {
            return decodeToCachedWav(sourcePath = null, contentUri = parsed, key = clean) ?: clean
        }
        return clean
    }

    private fun decodeToCachedWav(sourcePath: String?, contentUri: Uri?, key: String): String? {
        val keyHash = key.hashCode().toUInt().toString(16)
        val outWav = File(cacheDir, "viorik_dec_$keyHash.wav")
        if (outWav.exists() && outWav.length() > 44L) {
            return outWav.absolutePath
        }

        val tmpWav = File(cacheDir, "viorik_dec_$keyHash.tmp")
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        var pcmBytesWritten = 0L
        var sampleRate = 44100
        var channels = 2

        try {
            if (contentUri != null) {
                extractor.setDataSource(applicationContext, contentUri, null)
            } else if (sourcePath != null) {
                extractor.setDataSource(sourcePath)
            } else {
                return null
            }

            var audioTrackIndex = -1
            var trackFormat: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val fmt = extractor.getTrackFormat(i)
                val mime = fmt.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrackIndex = i
                    trackFormat = fmt
                    break
                }
            }
            if (audioTrackIndex < 0 || trackFormat == null) return null

            extractor.selectTrack(audioTrackIndex)
            val mime = trackFormat.getString(MediaFormat.KEY_MIME) ?: return null
            if (trackFormat.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                sampleRate = trackFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            }
            if (trackFormat.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                channels = trackFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceIn(1, 2)
            }

            codec = MediaCodec.createDecoderByType(mime)
            codec.configure(trackFormat, null, null, 0)
            codec.start()

            var pcmEncoding = AudioFormat.ENCODING_PCM_16BIT
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
                trackFormat.containsKey(MediaFormat.KEY_PCM_ENCODING)
            ) {
                pcmEncoding = trackFormat.getInteger(MediaFormat.KEY_PCM_ENCODING)
            }

            FileOutputStream(tmpWav).use { fos ->
                fos.write(ByteArray(44))

                val info = MediaCodec.BufferInfo()
                var sawInputEos = false
                var sawOutputEos = false
                var idleLoops = 0
                val maxIdleLoops = 600

                while (!sawOutputEos && idleLoops < maxIdleLoops) {
                    var progressed = false
                    if (!sawInputEos) {
                        val inIdx = codec.dequeueInputBuffer(10_000)
                        if (inIdx >= 0) {
                            progressed = true
                            val inBuf = codec.getInputBuffer(inIdx)
                            val sampleSize = if (inBuf != null) extractor.readSampleData(inBuf, 0) else -1
                            if (sampleSize < 0) {
                                codec.queueInputBuffer(inIdx, 0, 0, 0L, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                                sawInputEos = true
                            } else {
                                codec.queueInputBuffer(inIdx, 0, sampleSize, extractor.sampleTime, 0)
                                extractor.advance()
                            }
                        }
                    }

                    val outIdx = codec.dequeueOutputBuffer(info, 10_000)
                    when {
                        outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                            progressed = true
                            val outFmt = codec.outputFormat
                            if (outFmt.containsKey(MediaFormat.KEY_SAMPLE_RATE)) {
                                sampleRate = outFmt.getInteger(MediaFormat.KEY_SAMPLE_RATE).coerceAtLeast(8000)
                            }
                            if (outFmt.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) {
                                channels = outFmt.getInteger(MediaFormat.KEY_CHANNEL_COUNT).coerceAtLeast(1)
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N &&
                                outFmt.containsKey(MediaFormat.KEY_PCM_ENCODING)
                            ) {
                                pcmEncoding = outFmt.getInteger(MediaFormat.KEY_PCM_ENCODING)
                            }
                        }
                        outIdx >= 0 -> {
                            progressed = true
                            if (info.size > 0) {
                                val outBuf = codec.getOutputBuffer(outIdx)
                                if (outBuf != null) {
                                    outBuf.position(info.offset)
                                    outBuf.limit(info.offset + info.size)
                                    if (pcmEncoding == AudioFormat.ENCODING_PCM_FLOAT) {
                                        val floatView = outBuf.order(ByteOrder.LITTLE_ENDIAN).asFloatBuffer()
                                        val count = floatView.remaining()
                                        val pcm16 = ByteBuffer.allocate(count * 2).order(ByteOrder.LITTLE_ENDIAN)
                                        for (idx in 0 until count) {
                                            val f = floatView.get(idx).coerceIn(-1.0f, 1.0f)
                                            pcm16.putShort((f * 32767.0f).toInt().toShort())
                                        }
                                        val bytes = pcm16.array()
                                        fos.write(bytes)
                                        pcmBytesWritten += bytes.size.toLong()
                                    } else {
                                        val chunk = ByteArray(info.size)
                                        outBuf.get(chunk)
                                        fos.write(chunk)
                                        pcmBytesWritten += chunk.size.toLong()
                                    }
                                }
                            }
                            codec.releaseOutputBuffer(outIdx, false)
                            if ((info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                                sawOutputEos = true
                            }
                        }
                    }

                    if (progressed) {
                        idleLoops = 0
                    } else {
                        idleLoops++
                    }
                }
            }

            if (pcmBytesWritten <= 0L) {
                tmpWav.delete()
                return null
            }

            RandomAccessFile(tmpWav, "rw").use { raf ->
                raf.seek(0)
                val header = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
                val byteRate = sampleRate * channels * 2
                header.put("RIFF".toByteArray(Charsets.US_ASCII))
                header.putInt((36L + pcmBytesWritten).toInt())
                header.put("WAVE".toByteArray(Charsets.US_ASCII))
                header.put("fmt ".toByteArray(Charsets.US_ASCII))
                header.putInt(16)
                header.putShort(1.toShort())
                header.putShort(channels.toShort())
                header.putInt(sampleRate)
                header.putInt(byteRate)
                header.putShort((channels * 2).toShort())
                header.putShort(16.toShort())
                header.put("data".toByteArray(Charsets.US_ASCII))
                header.putInt(pcmBytesWritten.toInt())
                raf.write(header.array())
            }

            if (tmpWav.renameTo(outWav) || (outWav.exists() && outWav.length() > 44L)) {
                return outWav.absolutePath
            }
            return tmpWav.absolutePath
        } catch (_: Throwable) {
            tmpWav.delete()
            return null
        } finally {
            try {
                codec?.stop()
            } catch (_: Throwable) {}
            try {
                codec?.release()
            } catch (_: Throwable) {}
            try {
                extractor.release()
            } catch (_: Throwable) {}
        }
    }

    private fun isLikelyMusicTrack(
        title: String,
        displayName: String,
        album: String,
        rawPath: String,
        relativePath: String,
        durationMs: Long
    ): Boolean {
        val combinedPath = "$rawPath/$relativePath".lowercase().replace('\\', '/')
        val albumLower = album.lowercase()

        for (kw in NON_MUSIC_PATH_KEYWORDS) {
            if (combinedPath.contains(kw) || albumLower.contains(kw)) {
                return false
            }
        }

        val cleanDisplay = displayName.trim()
        val cleanTitle = title.trim()
        if (VOICE_CLIP_NAME_REGEX.matches(cleanDisplay) || VOICE_CLIP_NAME_REGEX.matches(cleanTitle)) {
            return false
        }

        if (durationMs in 1..14_999) {
            return false
        }
        val inMusicFolder = combinedPath.contains("/music/") || combinedPath.contains("/songs/")
        if (durationMs in 15_000..24_999 && !inMusicFolder) {
            return false
        }

        return true
    }

    @Suppress("DEPRECATION")
    private fun scanDeviceAudio(limit: Int = 50, offset: Int = 0): Map<String, Any> {
        val safeLimit = limit.coerceIn(1, 50)
        val safeOffset = offset.coerceAtLeast(0)
        val tracks = mutableListOf<Map<String, Any>>()
        var validMatchedCount = 0
        var hasMore = false
        val collection = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
        val projectionList = mutableListOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.DISPLAY_NAME
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projectionList.add(MediaStore.Audio.Media.RELATIVE_PATH)
        }
        val projection = projectionList.toTypedArray()

        val selection =
            "${MediaStore.Audio.Media.IS_MUSIC} != 0 AND " +
            "COALESCE(${MediaStore.Audio.Media.IS_RINGTONE}, 0) = 0 AND " +
            "COALESCE(${MediaStore.Audio.Media.IS_NOTIFICATION}, 0) = 0 AND " +
            "COALESCE(${MediaStore.Audio.Media.IS_ALARM}, 0) = 0"
        val sortOrder = "${MediaStore.Audio.Media.DATE_ADDED} DESC"

        try {
            contentResolver.query(
                collection,
                projection,
                selection,
                null,
                sortOrder
            )?.use { cursor ->
                val idCol = cursor.getColumnIndex(MediaStore.Audio.Media._ID)
                if (idCol < 0) {
                    return mapOf("tracks" to tracks, "hasMore" to false)
                }
                val titleCol = cursor.getColumnIndex(MediaStore.Audio.Media.TITLE)
                val artistCol = cursor.getColumnIndex(MediaStore.Audio.Media.ARTIST)
                val albumCol = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM)
                val durationCol = cursor.getColumnIndex(MediaStore.Audio.Media.DURATION)
                val dataCol = cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
                val displayCol = cursor.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME)
                val relPathCol = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    cursor.getColumnIndex(MediaStore.Audio.Media.RELATIVE_PATH)
                } else {
                    -1
                }

                while (cursor.moveToNext()) {
                    val id = cursor.getLong(idCol)
                    val title = if (titleCol >= 0) cursor.getString(titleCol) ?: "Unknown Track" else "Unknown Track"
                    val artist = if (artistCol >= 0) cursor.getString(artistCol) ?: "" else ""
                    val album = if (albumCol >= 0) cursor.getString(albumCol) ?: "" else ""
                    val durationMs = if (durationCol >= 0) cursor.getLong(durationCol).coerceAtLeast(0L) else 180_000L
                    val rawPath = if (dataCol >= 0) (cursor.getString(dataCol) ?: "") else ""
                    val displayName = if (displayCol >= 0) (cursor.getString(displayCol) ?: "") else ""
                    val relativePath = if (relPathCol >= 0) (cursor.getString(relPathCol) ?: "") else ""

                    if (!isLikelyMusicTrack(title, displayName, album, rawPath, relativePath, durationMs)) {
                        continue
                    }

                    if (validMatchedCount < safeOffset) {
                        validMatchedCount++
                        continue
                    }

                    if (tracks.size >= safeLimit) {
                        hasMore = true
                        break
                    }

                    val playableUri = try {
                        if (rawPath.isNotBlank() && File(rawPath).canRead()) {
                            rawPath
                        } else {
                            ContentUris.withAppendedId(collection, id).toString()
                        }
                    } catch (_: Exception) {
                        ContentUris.withAppendedId(collection, id).toString()
                    }

                    tracks.add(
                        mapOf(
                            "id" to "device-$id",
                            "title" to title,
                            "artist" to artist,
                            "album" to album,
                            "duration" to (durationMs / 1000L).toInt().coerceAtLeast(1),
                            "uri" to playableUri
                        )
                    )
                    validMatchedCount++
                }
            }
        } catch (_: SecurityException) {
        } catch (_: Exception) {
        }

        return mapOf(
            "tracks" to tracks,
            "hasMore" to hasMore
        )
    }

    private fun isAudioCacheEntry(file: File): Boolean {
        val name = file.name.lowercase()
        return name.startsWith("viorik_dec_") ||
            name.startsWith("viorik_src_") ||
            name.endsWith(".audio")
    }

    private fun folderStats(dir: File): Pair<Long, Int> {
        var bytes = 0L
        var count = 0
        dir.listFiles()?.forEach { child ->
            if (child.isDirectory) {
                val (subBytes, subCount) = folderStats(child)
                bytes += subBytes
                count += subCount
            } else {
                bytes += child.length().coerceAtLeast(0L)
                count += 1
            }
        }
        return bytes to count
    }

    private fun clearAudioCache(): Boolean {
        return try {
            cacheDir.listFiles()?.forEach { entry ->
                if (isAudioCacheEntry(entry)) {
                    if (entry.isDirectory) {
                        entry.deleteRecursively()
                    } else {
                        entry.delete()
                    }
                }
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun getAudioCacheStats(): Map<String, Any> {
        var totalBytes = 0L
        var fileCount = 0
        try {
            cacheDir.listFiles()?.forEach { entry ->
                if (isAudioCacheEntry(entry)) {
                    if (entry.isDirectory) {
                        val (dirBytes, dirCount) = folderStats(entry)
                        totalBytes += dirBytes
                        fileCount += dirCount
                    } else {
                        totalBytes += entry.length().coerceAtLeast(0L)
                        fileCount += 1
                    }
                }
            }
        } catch (_: Exception) {}
        return mapOf(
            "cacheBytes" to totalBytes,
            "cachedFiles" to fileCount
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST_CODE &&
            grantResults.any { it == PackageManager.PERMISSION_GRANTED }
        ) {
            mainHandler.post {
                if (!isFinishing && !isDestroyed) {
                    eventSink?.success(mapOf("permissionsGranted" to true))
                }
            }
        }
    }

    override fun onDestroy() {
        eventSink = null
        super.onDestroy()
    }
}
