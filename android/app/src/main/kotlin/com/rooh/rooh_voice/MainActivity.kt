package com.rooh.rooh_voice

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioPlaybackCaptureConfiguration
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.PowerManager
import android.provider.Settings
import android.os.ResultReceiver
import android.view.WindowManager
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channelName = "rooh/keepalive"
    private val phoneAudioChannelName = "rooh/phone_audio_capture"
    private val phoneAudioEventsName = "rooh/phone_audio_capture/events"
    private var previousVolumeStream: Int? = null
    private var roomAudioActive = false
    /** المايك شغّال: سماعة البلوتوث تتحول لوضع المكالمة حتى مايكها يشتغل. */
    private var roomMicActive = false
    private var startedBluetoothSco = false
    private var ownsCommunicationMode = false
    private var communicationListener: AudioManager.OnCommunicationDeviceChangedListener? = null
    private var claimedOutput: Int? = null
    private val routeHandler by lazy { Handler(mainLooper) }
    private val checkRoomRoute = Runnable {
        if (roomAudioActive) {
            val manager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            runCatching { applyRoomAudioRoute(manager) }
        }
    }
    private var changedCommunicationDevice = false
    /** قناة rooh/keepalive — نبلّغ Dart لمن تنربط/تنفك سماعة. */
    private var keepAliveChannel: MethodChannel? = null
    private val notifyHeadsetChanged = Runnable {
        runCatching { keepAliveChannel?.invokeMethod("headsetChanged", null) }
    }
    private var routeDeviceCallback: AudioDeviceCallback? = null
    private var phoneAudioEventSink: EventChannel.EventSink? = null
    private var pendingPhoneAudioResult: MethodChannel.Result? = null
    private var phoneAudioProjection: MediaProjection? = null
    @Volatile private var phoneAudioGain = 1f
    private var phoneAudioGainNow = 1f
    private var phoneAudioProjectionCallback: MediaProjection.Callback? = null
    private var phoneAudioRecord: AudioRecord? = null
    private var lastPhoneAudioRecoveryAt = -10000L
    private val playbackSequence = java.util.concurrent.atomic.AtomicInteger()
    private var phoneAudioThread: Thread? = null
    @Volatile private var phoneAudioCaptureRunning = false

    /* المحرّك يعيش بـRoohApplication (وية العملية)، والشاشة بس تتصل بيه —
     * سحب التطبيق من الخلفية ما يسد المحرّك ولا يقطع الغرفة. */
    override fun getCachedEngineId(): String = RoohApplication.ENGINE_ID

    override fun provideFlutterEngine(context: Context): FlutterEngine? =
        FlutterEngineCache.getInstance().get(RoohApplication.ENGINE_ID)

    override fun shouldDestroyEngineWithHost(): Boolean = false

    /* «اذا اني طاب بواجهة البرنامج ب الهاتف شاشة ما تنغلق … ورة 4 او 5
     * دقيقة دينسد»: طول ما واجهة البرنامج ظاهرة الشاشة تبقى شغّالة
     * (FLAG_KEEP_SCREEN_ON). من يطلع للخلفية أو يسد الشاشة بنفسه، النظام
     * يرجع لوقت الإطفاء الطبيعي — ما تصرف بطارية بالخلفية. */
    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun onResume() {
        super.onResume()
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        if (FlutterEngineCache.getInstance().get(RoohApplication.ENGINE_ID) == null) {
            FlutterEngineCache.getInstance().put(RoohApplication.ENGINE_ID, flutterEngine)
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .also { keepAliveChannel = it }
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "headsetConnected" -> {
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        result.success(runCatching { headsetConnected(am) }.getOrDefault(false))
                    }
                    "start" -> {
                        val title = call.argument<String>("title") ?: "ملتقانا الصوتي"
                        val text = call.argument<String>("text") ?: "متصل بالغرفة الصوتية"
                        startKeepAlive(title, text)
                        result.success(true)
                    }
                    "update" -> {
                        val title = call.argument<String>("title") ?: "ملتقانا الصوتي"
                        val text = call.argument<String>("text") ?: "متصل بالغرفة الصوتية"
                        val onMic = call.argument<Boolean>("onMic") ?: false
                        RoohKeepAliveService.update(applicationContext, title, text, onMic)
                        result.success(true)
                    }
                    "stop" -> {
                        stopService(Intent(this, RoohKeepAliveService::class.java))
                        result.success(true)
                    }
                    // الإشعار بعده موجود (الخدمة شغالة) — يعني بعدني بالغرفة
                    // حتى لو النظام قتل التطبيق لمن انسحب من الخلفية.
                    "isRunning" -> result.success(RoohKeepAliveService.running)
                    "navColor" -> {
                        // شريط أزرار الرجوع بنفس لون شريط الإشعارات (لون
                        // الغرفة أغمق شوية). أندرويد 15 يتجاهل اللون ويخليه
                        // شفاف — وهناك Flutter يرسم اللون تحته.
                        val color = (call.argument<Number>("color") ?: 0).toInt()
                        val lightIcons = call.argument<Boolean>("lightIcons") ?: true
                        try {
                            @Suppress("DEPRECATION")
                            window.navigationBarColor = color
                            // «بالناسخ شريط الإشعارات فوك يطلع بنفسجي» (v6.59.66):
                            // نثبّت لونه من أندرويد نفسه هم (بعض النواسخ ما
                            // تطبّق لون Flutter) — نفس لون شريط الرجوع.
                            @Suppress("DEPRECATION")
                            window.statusBarColor = color
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                                window.isNavigationBarContrastEnforced = false
                            }
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                val decor = window.decorView
                                @Suppress("DEPRECATION")
                                decor.systemUiVisibility = if (lightIcons) {
                                    decor.systemUiVisibility and
                                        android.view.View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR.inv()
                                } else {
                                    decor.systemUiVisibility or
                                        android.view.View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR
                                }
                            }
                        } catch (_: Throwable) {
                        }
                        result.success(true)
                    }
                    "batteryExempt" -> result.success(isBatteryExempt())
                    "requestBatteryExempt" -> {
                        requestBatteryExemption()
                        result.success(true)
                    }
                    "speaker" -> {
                        setCallAudio(call.argument<Boolean>("on") ?: false)
                        result.success(true)
                    }
                    "audioRoute" -> {
                        roomMicActive = call.argument<Boolean>("mic") ?: false
                        // البرنامج يبدّل المسار قبل ما يفتح المايك — ما نحتاج نعيد فتحه.
                        echoReopenSuppressed = true
                        try {
                            setCallAudio(call.argument<Boolean>("on") ?: false)
                        } finally {
                            echoReopenSuppressed = false
                        }
                        result.success(true)
                    }
                    // اتصال هاتفي شغّال (رنّة أو مكالمة) — بدون أي صلاحية إضافية.
                    "phoneCall" -> {
                        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val mode = am.mode
                        result.success(
                            mode == AudioManager.MODE_IN_CALL ||
                                mode == AudioManager.MODE_RINGTONE
                        )
                    }
                    // رجّة قصيرة مرتين (لمن أحد يذكر اسمي بالعام).
                    "vibrate" -> {
                        try {
                            @Suppress("DEPRECATION")
                            val vibrator =
                                getSystemService(Context.VIBRATOR_SERVICE) as android.os.Vibrator
                            val pattern = longArrayOf(0L, 180L, 110L, 180L)
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                vibrator.vibrate(
                                    android.os.VibrationEffect.createWaveform(pattern, -1)
                                )
                            } else {
                                @Suppress("DEPRECATION")
                                vibrator.vibrate(pattern, -1)
                            }
                        } catch (_: Throwable) {}
                        result.success(true)
                    }
                    // معرّف تثبيت عشوائي فقط؛ لا نعرض معرّفات النظام أو بصمات العتاد.
                    "installId" -> result.success(installId())
                    "systemArabicFont" -> result.success(systemArabicFont())
                    "videoChip" -> result.success(videoChip())
                    // الصورة المؤقتة: ما ينطلع سكرين (ولا تسجيل شاشة) وقت تنعرض.
                    "secureScreen" -> {
                        val on = call.argument<Boolean>("on") == true
                        runOnUiThread {
                            try {
                                if (on) {
                                    window.setFlags(
                                        WindowManager.LayoutParams.FLAG_SECURE,
                                        WindowManager.LayoutParams.FLAG_SECURE,
                                    )
                                } else {
                                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                                }
                            } catch (_: Throwable) {}
                        }
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, phoneAudioChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> requestPhoneAudioCapture(result)
                    "stop" -> {
                        stopPhoneAudioCapture()
                        result.success(null)
                    }
                    // مستوى صوت المشاركة (0–2): ينطبق على الصوت قبل الترميز،
                    // فيتنصّى/يعلى عند كل اللي بالغرفة.
                    "gain" -> {
                        val g = (call.argument<Number>("gain") ?: 1.0).toFloat()
                        phoneAudioGain = g.coerceIn(0f, 1f)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, phoneAudioEventsName)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    phoneAudioEventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    phoneAudioEventSink = null
                }
            })
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PHONE_AUDIO_CAPTURE_REQUEST) return

        val pending = pendingPhoneAudioResult
        if (pending == null) return
        if (resultCode != Activity.RESULT_OK || data == null) {
            pendingPhoneAudioResult = null
            pending.success(false)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            pendingPhoneAudioResult = null
            pending.error("unsupported", "Android 10 أو أحدث مطلوب", null)
            return
        }
        val approvedData = data

        val readyReceiver = object : ResultReceiver(Handler(mainLooper)) {
            override fun onReceiveResult(serviceResultCode: Int, resultData: android.os.Bundle?) {
                if (pendingPhoneAudioResult !== pending) return
                if (serviceResultCode != Activity.RESULT_OK) {
                    pendingPhoneAudioResult = null
                    updateProjectionForeground(false)
                    pending.error("service_start_failed", "تعذّر تشغيل خدمة مشاركة الصوت", null)
                    return
                }
                startApprovedPhoneAudioCapture(resultCode, approvedData, pending)
            }
        }
        updateProjectionForeground(true, readyReceiver)
        Handler(mainLooper).postDelayed({
            if (pendingPhoneAudioResult === pending) {
                pendingPhoneAudioResult = null
                updateProjectionForeground(false)
                pending.error("service_timeout", "انتهت مهلة تشغيل خدمة مشاركة الصوت", null)
            }
        }, PHONE_AUDIO_SERVICE_ACK_TIMEOUT_MS)
    }

    private fun startApprovedPhoneAudioCapture(
        resultCode: Int,
        data: Intent,
        pending: MethodChannel.Result,
    ) {
        try {
            val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            val projection = manager.getMediaProjection(resultCode, data)
                ?: throw IllegalStateException("MediaProjection permission was not granted")
            lastPhoneAudioRecoveryAt = -10000L
            phoneAudioProjection = projection
            refreshPlaybackRoute()
            val callback = object : MediaProjection.Callback() {
                override fun onStop() {
                    runOnUiThread {
                        if (phoneAudioProjection === projection) {
                            phoneAudioProjection = null
                            phoneAudioProjectionCallback = null
                            stopPhoneAudioRecord()
                            refreshPlaybackRoute()
                            updateProjectionForeground(false)
                            phoneAudioEventSink?.success(mapOf("type" to "stopped"))
                        }
                    }
                }
            }
            phoneAudioProjectionCallback = callback
            projection.registerCallback(callback, Handler(mainLooper))

            if (!startPhoneAudioRecord(projection)) {
                pendingPhoneAudioResult = null
                stopPhoneAudioCapture()
                pending.error("capture_failed", "تعذّر بدء التقاط صوت الهاتف", null)
                return
            }
            pendingPhoneAudioResult = null
            pending.success(true)
        } catch (error: Throwable) {
            pendingPhoneAudioResult = null
            stopPhoneAudioCapture()
            updateProjectionForeground(false)
            pending.error("capture_failed", "تعذّر بدء مشاركة صوت الهاتف", null)
        }
    }

    private fun requestPhoneAudioCapture(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("unsupported", "Android 10 أو أحدث مطلوب", null)
            return
        }
        if (phoneAudioCaptureRunning) {
            result.success(true)
            return
        }
        if (pendingPhoneAudioResult != null) {
            result.error("request_pending", "طلب موافقة صوت الهاتف ما زال مفتوحاً", null)
            return
        }
        try {
            val manager = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            pendingPhoneAudioResult = result
            startActivityForResult(manager.createScreenCaptureIntent(), PHONE_AUDIO_CAPTURE_REQUEST)
        } catch (error: Throwable) {
            pendingPhoneAudioResult = null
            result.error("projection_request_failed", "تعذّر طلب موافقة النظام", null)
        }
    }

    private fun startPhoneAudioRecord(projection: MediaProjection): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val config = AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .excludeUid(android.os.Process.myUid())
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .build()
        val format = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(PHONE_AUDIO_INPUT_RATE)
            .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
            .build()
        val minimum = AudioRecord.getMinBufferSize(
            PHONE_AUDIO_INPUT_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
        )
        if (minimum <= 0) return false

        val recorder = AudioRecord.Builder()
            .setAudioFormat(format)
            .setBufferSizeInBytes(maxOf(minimum * 2, PHONE_AUDIO_BUFFER_BYTES))
            .setAudioPlaybackCaptureConfig(config)
            .build()
        if (recorder.state != AudioRecord.STATE_INITIALIZED) {
            recorder.release()
            return false
        }
        return try {
            recorder.startRecording()
            phoneAudioRecord = recorder
            phoneAudioCaptureRunning = true
            phoneAudioThread = Thread({ readPhoneAudio(recorder) }, "rooh-phone-audio").apply {
                start()
            }
            true
        } catch (_: Throwable) {
            try { recorder.release() } catch (_: Throwable) {}
            phoneAudioRecord = null
            phoneAudioCaptureRunning = false
            false
        }
    }

    private fun readPhoneAudio(recorder: AudioRecord) {
        val input = ShortArray(PHONE_AUDIO_INPUT_SAMPLES)
        val frame = ByteArray(PHONE_AUDIO_FRAME_BYTES)
        var frameSamples = 0
        var decimationSamples = 0
        var decimationSum = 0
        var opus = runCatching {
            ShareOpusEncoder(playbackSequence::getAndIncrement) { packet ->
                runOnUiThread {
                    if (phoneAudioRecord === recorder && phoneAudioCaptureRunning) phoneAudioEventSink?.success(packet)
                }
            }
        }.getOrNull()
        /* 6.59.77 «ما اريد تأخير ابد بالمشاركة»: إذا الخيط تأخر مرة وحدة
         * (الهاتف مشغول)، الصوت يتكدّس بمخزن الالتقاط (لحد ٢٠٠ms) ويبقى
         * التأخير ثابت طول المشاركة. هسه كل نص ثانية نقيس الكدسة من وقت
         * الالتقاط الحقيقي، وإذا صارت أكثر من ٦٠ms نرمي الزايد ونرجع للحي. */
        var framesRead = 0L
        var readsSinceCheck = 0
        val stamp = android.media.AudioTimestamp()
        val discard = ShortArray(PHONE_AUDIO_BUFFER_BYTES / 2)
        try {
            runCatching {
                android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_URGENT_AUDIO)
            }.onFailure {
                runCatching { android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_AUDIO) }
            }
            while (phoneAudioCaptureRunning && !Thread.currentThread().isInterrupted) {
                if (++readsSinceCheck >= 25) {
                    readsSinceCheck = 0
                    val backlog = runCatching {
                        if (recorder.getTimestamp(stamp, android.media.AudioTimestamp.TIMEBASE_MONOTONIC) ==
                            AudioRecord.SUCCESS) {
                            val ahead = (System.nanoTime() - stamp.nanoTime) * PHONE_AUDIO_INPUT_RATE / 1_000_000_000L
                            stamp.framePosition + maxOf(0L, ahead) - framesRead
                        } else 0L
                    }.getOrDefault(0L)
                    if (backlog > PHONE_AUDIO_INPUT_SAMPLES * 3) {
                        val drop = minOf(backlog - PHONE_AUDIO_INPUT_SAMPLES, discard.size.toLong()).toInt()
                        val dropped = recorder.read(discard, 0, drop, AudioRecord.READ_NON_BLOCKING)
                        if (dropped > 0) framesRead += dropped
                    }
                }
                val count = recorder.read(input, 0, input.size, AudioRecord.READ_BLOCKING)
                if (count > 0) framesRead += count
                if (count == AudioRecord.ERROR_DEAD_OBJECT) {
                    runOnUiThread {
                        if (phoneAudioRecord === recorder && phoneAudioCaptureRunning) {
                            val projection = phoneAudioProjection
                            val now = android.os.SystemClock.elapsedRealtime()
                            stopPhoneAudioRecord()
                            val canRetry = now - lastPhoneAudioRecoveryAt >= 5000
                            lastPhoneAudioRecoveryAt = now
                            val recovered = projection != null && canRetry &&
                                runCatching { startPhoneAudioRecord(projection) }.getOrDefault(false)
                            if (!recovered) {
                                stopPhoneAudioCapture()
                                phoneAudioEventSink?.success(mapOf("type" to "stopped"))
                            }
                        }
                    }
                    return
                }
                if (count < 0) throw IllegalStateException("AudioRecord read failed: $count")
                // مستوى المشاركة: ينتقل بنعومة على طول المقطع (بلا طقطقة)،
                // وأقصاه 1 (الصوت الأصلي) — فما يتشوه ولا يوشوش.
                val target = phoneAudioGain
                val start = phoneAudioGainNow
                if (target != 1f || start != 1f) {
                    val step = if (count > 0) (target - start) / count else 0f
                    var g = start
                    for (index in 0 until count) {
                        g += step
                        input[index] = (input[index] * g).toInt()
                            .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
                    }
                    phoneAudioGainNow = target
                }
                val encoder = opus
                if (encoder != null) {
                    try {
                        encoder.write(input, count)
                        continue
                    } catch (_: Exception) {
                        runCatching { encoder.close() }
                        opus = null
                    }
                }
                for (index in 0 until count) {
                    decimationSum += input[index].toInt()
                    decimationSamples += 1
                    if (decimationSamples < PHONE_AUDIO_DOWNSAMPLE_FACTOR) continue
                    val sample = (decimationSum / PHONE_AUDIO_DOWNSAMPLE_FACTOR)
                        .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                    frame[frameSamples * 2] = (sample and 0xff).toByte()
                    frame[frameSamples * 2 + 1] = ((sample shr 8) and 0xff).toByte()
                    frameSamples += 1
                    decimationSamples = 0
                    decimationSum = 0
                    if (frameSamples == PHONE_AUDIO_FRAME_SAMPLES) {
                        val output = frame.copyOf()
                        runOnUiThread {
                            if (phoneAudioRecord === recorder && phoneAudioCaptureRunning) phoneAudioEventSink?.success(output)
                        }
                        frameSamples = 0
                    }
                }
            }
        } catch (_: Throwable) {
            if (phoneAudioCaptureRunning) {
                runOnUiThread {
                    if (phoneAudioRecord === recorder && phoneAudioCaptureRunning) {
                        phoneAudioEventSink?.success(mapOf("type" to "stopped"))
                        stopPhoneAudioCapture()
                    }
                }
            }
        } finally {
            runCatching { opus?.close() }
        }
    }

    private fun stopPhoneAudioRecord() {
        phoneAudioCaptureRunning = false
        val recorder = phoneAudioRecord
        phoneAudioRecord = null
        try {
            if (recorder?.recordingState == AudioRecord.RECORDSTATE_RECORDING) recorder.stop()
        } catch (_: Throwable) {}
        try { recorder?.release() } catch (_: Throwable) {}
        phoneAudioThread?.interrupt()
        phoneAudioThread = null
    }

    private fun stopPhoneAudioCapture() {
        val hadProjection = phoneAudioProjection != null || phoneAudioCaptureRunning
        stopPhoneAudioRecord()
        val projection = phoneAudioProjection
        val callback = phoneAudioProjectionCallback
        phoneAudioProjection = null
        phoneAudioProjectionCallback = null
        try {
            if (projection != null && callback != null) projection.unregisterCallback(callback)
        } catch (_: Throwable) {}
        try { projection?.stop() } catch (_: Throwable) {}
        if (hadProjection) {
            refreshPlaybackRoute()
            updateProjectionForeground(false)
        }
    }

    private fun updateProjectionForeground(
        active: Boolean,
        readyReceiver: ResultReceiver? = null,
    ) {
        try {
            RoohKeepAliveService.update(
                applicationContext,
                "ملتقانا الصوتي",
                if (active) "مشاركة صوت الهاتف مع الغرفة" else "متصل بالغرفة الصوتية",
                onMic = true,
                projectionActive = active,
                readyReceiver = readyReceiver,
            )
        } catch (_: Throwable) {}
    }

    /** يختار مكبر الهاتف عند غياب سماعة، ويتابع توصيل/فصل أجهزة الصوت. */
    private fun setCallAudio(active: Boolean) {
        val am = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        try {
            if (active) {
                if (!roomAudioActive) {
                    previousVolumeStream = volumeControlStream
                    volumeControlStream = AudioManager.STREAM_MUSIC
                    roomAudioActive = true
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val listener = AudioManager.OnCommunicationDeviceChangedListener { device ->
                            if (roomAudioActive && (device == null ||
                                    device.type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE)) {
                                runCatching { applyRoomAudioRoute(am) }
                            }
                        }
                        runCatching {
                            am.addOnCommunicationDeviceChangedListener(mainExecutor, listener)
                            communicationListener = listener
                        }
                    }
                    runCatching { registerRouteDeviceCallback(am) }
                }
                routeHandler.removeCallbacks(checkRoomRoute)
                checkRoomRoute.run()
                return
            }

            if (!roomAudioActive) return
            roomAudioActive = false
            routeHandler.removeCallbacks(checkRoomRoute)
            routeHandler.removeCallbacks(notifyHeadsetChanged)
            claimedOutput = null
            roomMicActive = false
            shareEchoActive = false
            if (shareSpeakerForced) {
                shareSpeakerForced = false
                @Suppress("DEPRECATION")
                runCatching { am.isSpeakerphoneOn = false }
            }
            if (startedBluetoothSco) {
                try {
                    @Suppress("DEPRECATION")
                    am.isBluetoothScoOn = false
                    @Suppress("DEPRECATION")
                    am.stopBluetoothSco()
                } catch (_: Throwable) {}
                startedBluetoothSco = false
            }
            routeDeviceCallback?.let {
                try {
                    am.unregisterAudioDeviceCallback(it)
                } catch (_: Throwable) {}
            }
            routeDeviceCallback = null

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                communicationListener?.let { am.removeOnCommunicationDeviceChangedListener(it) }
                communicationListener = null
                if (changedCommunicationDevice) am.clearCommunicationDevice()
            }
        } catch (_: Throwable) {
            // بعض الشركات ترفض تغيير المسار؛ نكمل التطبيق بلا تعطيل.
        } finally {
            if (!active) {
                previousVolumeStream?.let { volumeControlStream = it }
                previousVolumeStream = null
                if (ownsCommunicationMode && am.mode == AudioManager.MODE_IN_COMMUNICATION) {
                    runCatching { am.mode = AudioManager.MODE_NORMAL }
                }
                ownsCommunicationMode = false
                changedCommunicationDevice = false
            }
        }
    }

    private fun refreshPlaybackRoute() {
        if (!roomAudioActive) return
        routeHandler.removeCallbacks(checkRoomRoute)
        checkRoomRoute.run()
    }

    private fun registerRouteDeviceCallback(am: AudioManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || routeDeviceCallback != null) return
        val callback = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(addedDevices: Array<AudioDeviceInfo>) {
                if (roomAudioActive) runCatching { applyRoomAudioRoute(am) }
                if (addedDevices.any { isHeadsetType(it.type) }) headsetRouteChanged()
                recheckRouteSoon()
            }

            override fun onAudioDevicesRemoved(removedDevices: Array<AudioDeviceInfo>) {
                if (roomAudioActive) runCatching { applyRoomAudioRoute(am) }
                if (removedDevices.any { isHeadsetType(it.type) }) headsetRouteChanged()
                recheckRouteSoon()
            }
        }
        routeDeviceCallback = callback
        am.registerAudioDeviceCallback(callback, Handler(mainLooper))
    }

    /* «اني على المايك وربطت سماعة، المفروض المايكرفون يتحول فوراً — لا كاعد
     * لازم انزل من المايك واصعد»: التسجيل المفتوح يبقى على المايك القديم
     * بأغلب الهواتف. فنبلّغ Dart (بعد ما يستقر الربط) وهو يعيد فتح المايك
     * على السماعة الجديدة بلا ما ينزل من الدور. */
    private fun headsetRouteChanged() {
        if (!roomAudioActive) return
        routeHandler.removeCallbacks(notifyHeadsetChanged)
        routeHandler.postDelayed(notifyHeadsetChanged, 900)
    }

    /* 6.59.79: لمن تنفك سماعة (خصوصاً بلوتوث)، قائمة الأجهزة ممكن تبقى
     * لحظة تقول «أكو سماعة». نرجع نفحص المسار بعد شوية حتى ما يبقى على
     * وضع السماعة وهو بالمكبر. */
    private fun recheckRouteSoon() {
        if (!roomAudioActive) return
        routeHandler.removeCallbacks(checkRoomRoute)
        routeHandler.postDelayed(checkRoomRoute, 700)
        routeHandler.postDelayed(checkRoomRoute, 1800)
    }

    private fun isHeadsetType(type: Int): Boolean =
        isWiredOutput(type) || isBluetoothCommunicationOutput(type) ||
            type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP

    private fun headsetConnected(am: AudioManager): Boolean {
        val outputs = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        return outputs.any { isHeadsetType(it.type) }
    }

    /* 6.59.76 «بحدي على المايك وسويت مشاركة — صوت الأغنية يطلع مرتين»:
     * الأغنية تروح للغرفة من المشاركة، وبنفس الوقت تطلع من سماعة الهاتف
     * والمايك يلتقطها. إلغاء الصدى مال WebRTC ما يعرف صوت التطبيقات
     * الثانية، بس إلغاء الصدى مال الهاتف نفسه (مثل مكالمة واتساب) يشيل كل
     * اللي يطلع من السماعة — ويشتغل بوضع «اتصال». فطول ما المشاركة شغّالة
     * وماكو سماعة: وضع اتصال + المكبر، والمايك ينفتح من جديد حتى يرتبط بيه.
     * لمن توكف المشاركة أو تربط سماعة يرجع كل شي مثل قبل. */
    /* 6.59.78 «مشترك بلا سماعة — بعده صدى، حتى إذا الثاني لابس سماعة صوته
     * يرجعله»: إلغاء الصدى البرمجي وحده ما كفى بهواتف هواية. هسه أي واحد
     * صاعد على المايك بلا سماعة ينحط بوضع «اتصال» على المكبر — نفس مسار
     * مكالمة واتساب سبيكر — حتى يشتغل إلغاء الصدى مال الهاتف نفسه (يشيل كل
     * اللي يطلع من السماعة: صوت الثاني، الأغنية، المشاركة). يرجع للعادي
     * لمن ينزل من المايك أو يربط سماعة. */
    private var shareEchoActive = false
    private var shareSpeakerForced = false
    private var echoReopenSuppressed = false

    private fun applyShareEchoRoute(am: AudioManager): Boolean {
        /* 6.59.79: صوت الناس صار ينلغى بإلغاء الصدى البرمجي (يعرف صوت الغرفة
         * بالضبط)، فوضع «اتصال» يرجع بس للمشاركة — حتى صوت الأغنية اللي يطلع
         * من تطبيق ثاني ينشال، وصوت الغرفة يبقى بمستواه الطبيعي بباقي الوقت. */
        val wanted = roomMicActive && phoneAudioProjection != null && !headsetConnected(am)
        if (!wanted) {
            if (shareEchoActive) {
                shareEchoActive = false
                if (shareSpeakerForced) {
                    shareSpeakerForced = false
                    @Suppress("DEPRECATION")
                    runCatching { am.isSpeakerphoneOn = false }
                }
                if (!echoReopenSuppressed) headsetRouteChanged()
            }
            return false
        }
        if (am.mode == AudioManager.MODE_NORMAL) {
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            ownsCommunicationMode = true
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val speaker = am.availableCommunicationDevices
                .firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER }
            if (speaker != null && am.communicationDevice?.id != speaker.id &&
                runCatching { am.setCommunicationDevice(speaker) }.getOrDefault(false)) {
                claimedOutput = speaker.id
                changedCommunicationDevice = true
            }
        } else {
            @Suppress("DEPRECATION")
            if (!am.isSpeakerphoneOn) {
                runCatching { am.isSpeakerphoneOn = true }
                shareSpeakerForced = true
            }
        }
        if (!shareEchoActive) {
            shareEchoActive = true
            // إذا المايك جان مفتوح قبل الوضع الجديد، ينفتح من جديد حتى يرتبط بيه.
            if (!echoReopenSuppressed) headsetRouteChanged()
        }
        return true
    }

    private fun applyRoomAudioRoute(am: AudioManager) {
        if (am.mode == AudioManager.MODE_IN_CALL || am.mode == AudioManager.MODE_RINGTONE) return
        if (applyShareEchoRoute(am)) return
        val outputs = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        val wired = outputs.any { isWiredOutput(it.type) }
        val bluetoothA2dp = outputs.any { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP }
        val headsetTargets = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            am.availableCommunicationDevices.filter { isBluetoothCommunicationOutput(it.type) }
        } else emptyList()
        val bluetoothCall = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            headsetTargets.isNotEmpty()
        } else outputs.any { isBluetoothCommunicationOutput(it.type) }
        // USAGE_MEDIA follows the media speaker, wired, USB or A2DP output.
        // Only an active Bluetooth microphone needs a communication route.
        val useHeadsetMic = roomMicActive && phoneAudioProjection == null && !wired &&
            (bluetoothCall || (Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
                bluetoothA2dp && am.isBluetoothScoAvailableOffCall))
        if (!useHeadsetMic) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && changedCommunicationDevice) {
                changedCommunicationDevice = false
                claimedOutput = null
                am.clearCommunicationDevice()
            }
            @Suppress("DEPRECATION")
            if (startedBluetoothSco) {
                startedBluetoothSco = false
                am.isBluetoothScoOn = false
                am.stopBluetoothSco()
            }
            if (ownsCommunicationMode && am.mode == AudioManager.MODE_IN_COMMUNICATION) {
                am.mode = AudioManager.MODE_NORMAL
                ownsCommunicationMode = false
            }
            return
        }
        if (am.mode == AudioManager.MODE_NORMAL) {
            am.mode = AudioManager.MODE_IN_COMMUNICATION
            ownsCommunicationMode = true
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // سماعة البلوتوث تطلع هنا كجهاز مكالمة حتى لو المخرج الحالي A2DP.
            for (target in headsetTargets) {
                // Claim even an already active route once: the default can change later.
                if (claimedOutput == target.id && am.communicationDevice?.id == target.id) break
                if (runCatching { am.setCommunicationDevice(target) }.getOrDefault(false)) {
                    claimedOutput = target.id
                    changedCommunicationDevice = true
                    break
                }
            }
            return
        }

        // أندرويد 11 وأقدم: مايك البلوتوث يحتاج قناة SCO.
        // SCO carries both the headset microphone and communication audio on older Android.
        @Suppress("DEPRECATION")
        if (!startedBluetoothSco) {
            am.startBluetoothSco()
            am.isBluetoothScoOn = true
            startedBluetoothSco = true
        }
    }

    private fun isWiredOutput(type: Int): Boolean =
        type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
            type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
            type == AudioDeviceInfo.TYPE_USB_HEADSET ||
            type == AudioDeviceInfo.TYPE_USB_DEVICE ||
            type == AudioDeviceInfo.TYPE_USB_ACCESSORY

    private fun isBluetoothCommunicationOutput(type: Int): Boolean =
        type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
            (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
                type == AudioDeviceInfo.TYPE_BLE_HEADSET)

    override fun onDestroy() {
        setCallAudio(false)
        super.onDestroy()
    }

    /**
     * يوصلنا هذا لما المستخدم يدوس على إشعار الغرفة والتطبيق شغال.
     * نحدّث الـIntent حتى المهمة ترجع قدّام على طول.
     */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
    }

    private fun startKeepAlive(title: String, text: String) {
        val intent = Intent(this, RoohKeepAliveService::class.java).apply {
            putExtra(RoohKeepAliveService.EXTRA_TITLE, title)
            putExtra(RoohKeepAliveService.EXTRA_TEXT, text)
        }
        // 6.59.72: أندرويد 12+ يرمي استثناء إذا انطلبت من الخلفية — ما ننهار.
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(intent)
            } else {
                startService(intent)
            }
        } catch (_: Throwable) {
        }
    }

    /// أندرويد يوفّر البطارية ويقتل التطبيقات — نطلب استثناء حتى ما يصير.
    private fun isBatteryExempt(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return true
        val power = getSystemService(POWER_SERVICE) as PowerManager
        return power.isIgnoringBatteryOptimizations(packageName)
    }

    private fun requestBatteryExemption() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return
        if (isBatteryExempt()) return
        try {
            val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                data = Uri.parse("package:$packageName")
            }
            startActivity(intent)
        } catch (_: Throwable) {
            try {
                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            } catch (_: Throwable) {
            }
        }
    }
    /* معرّف تثبيت عشوائي خاص بالتطبيق. لا يعتمد على Android ID أو العتاد. */
    private fun installId(): String {
        val file = android.util.AtomicFile(java.io.File(noBackupFilesDir, "rooh-install-id"))
        val existing = runCatching { String(file.readFully(), Charsets.US_ASCII) }.getOrNull()
        if (existing != null && Regex("[a-f0-9]{32}").matches(existing)) return existing
        val id = java.util.UUID.randomUUID().toString().replace("-", "")
        val output = file.startWrite()
        try {
            output.write(id.toByteArray(Charsets.US_ASCII))
            file.finishWrite(output)
        } catch (error: Exception) {
            file.failWrite(output)
            throw error
        }
        return id
    }

    /**
     * معلومات المعالج للكامرة: «اغلب هواتف ريلمي من يفتحون الكامرة تطلع
     * سودة». هواتف ريلمي/اوبو اغلبها MediaTek، وترميز الفيديو بالعتاد مالتها
     * بـWebRTC يطلع اسود عند المشاهد. فلاتر يقرر منها يشغّل الترميز البرمجي.
     */
    private fun videoChip(): Map<String, String> {
        val out = HashMap<String, String>()
        out["manufacturer"] = Build.MANUFACTURER ?: ""
        out["brand"] = Build.BRAND ?: ""
        out["hardware"] = Build.HARDWARE ?: ""
        out["board"] = Build.BOARD ?: ""
        out["model"] = Build.MODEL ?: ""
        if (Build.VERSION.SDK_INT >= 31) {
            out["socManufacturer"] = Build.SOC_MANUFACTURER ?: ""
            out["socModel"] = Build.SOC_MODEL ?: ""
        }
        out["sdk"] = Build.VERSION.SDK_INT.toString()
        return out
    }

    /**
     * خط العربي اللي يستعمله النظام نفسه بالتطبيقات العادية (مثل المرجع).
     *
     * فلاتر يختار نسخة «elegant» من الخط العربي، والتطبيقات العادية تختار
     * نسخة الواجهة («compact») — بهواتف سامسونگ وغيرها هذا خط مختلف تماماً،
     * فالكلام بالعام يطلع بشكل ثاني. هنا نسأل النظام: أي ملف خط يرسم العربي
     * (عادي وعريض) بالضبط مثل TextView، ونرجّع مساره حتى فلاتر يحمّله.
     */
    private fun systemArabicFont(): Map<String, Any> {
        val out = HashMap<String, Any>()
        if (Build.VERSION.SDK_INT >= 31) {
            try {
                shapedArabicFont(false)?.let {
                    out["regular"] = it.first
                    out["regularIndex"] = it.second
                }
                shapedArabicFont(true)?.let {
                    out["bold"] = it.first
                    out["boldIndex"] = it.second
                }
            } catch (_: Throwable) {}
        }
        if (!out.containsKey("regular")) {
            try { out.putAll(arabicFontFromXml()) } catch (_: Throwable) {}
        }
        return out
    }

    private fun shapedArabicFont(bold: Boolean): Pair<String, Int>? {
        if (Build.VERSION.SDK_INT < 31) return null
        val paint = android.graphics.Paint()
        paint.textSize = 40f
        paint.typeface = android.graphics.Typeface.create(
            android.graphics.Typeface.DEFAULT,
            if (bold) android.graphics.Typeface.BOLD else android.graphics.Typeface.NORMAL,
        )
        val text = "مرحبا"
        val glyphs = android.graphics.text.TextRunShaper.shapeTextRun(
            text, 0, text.length, 0, text.length, 0f, 0f, true, paint,
        )
        for (i in 0 until glyphs.glyphCount()) {
            val font = glyphs.getFont(i)
            val file = font.file ?: continue
            return Pair(file.absolutePath, font.ttcIndex)
        }
        return null
    }

    /** أندرويد أقدم من 12: نقرا fonts.xml وناخذ نسخة الواجهة (compact). */
    private fun arabicFontFromXml(): Map<String, Any> {
        val out = HashMap<String, Any>()
        val xml = listOf("/system/etc/fonts.xml", "/system/etc/font_fallback.xml")
            .map { java.io.File(it) }
            .firstOrNull { it.canRead() }
            ?.readText() ?: return out
        val familyRe = Regex("<family([^>]*)>(.*?)</family>", RegexOption.DOT_MATCHES_ALL)
        val fontRe = Regex("<font([^>]*)>\\s*([^<\\s]+)\\s*(?:<|</font>)", RegexOption.DOT_MATCHES_ALL)
        var best: MatchResult? = null
        for (m in familyRe.findAll(xml)) {
            val attrs = m.groupValues[1]
            if (!attrs.contains("und-Arab")) continue
            if (attrs.contains("elegant")) { if (best == null) best = m; continue }
            best = m
            break
        }
        val family = best ?: return out
        for (f in fontRe.findAll(family.groupValues[2])) {
            val attrs = f.groupValues[1]
            if (attrs.contains("italic")) continue
            val weight = Regex("weight=\"(\\d+)\"").find(attrs)?.groupValues?.get(1)?.toIntOrNull() ?: 400
            val index = Regex("index=\"(\\d+)\"").find(attrs)?.groupValues?.get(1)?.toIntOrNull() ?: 0
            val path = "/system/fonts/" + f.groupValues[2].trim()
            if (!java.io.File(path).canRead()) continue
            if (weight == 400 && !out.containsKey("regular")) {
                out["regular"] = path
                out["regularIndex"] = index
            } else if (weight == 700 && !out.containsKey("bold")) {
                out["bold"] = path
                out["boldIndex"] = index
            }
        }
        return out
    }

    companion object {
        private const val PHONE_AUDIO_CAPTURE_REQUEST = 0x5241
        private const val PHONE_AUDIO_SERVICE_ACK_TIMEOUT_MS = 5_000L
        private const val PHONE_AUDIO_INPUT_RATE = 48_000
        private const val PHONE_AUDIO_INPUT_SAMPLES = 960
        private const val PHONE_AUDIO_DOWNSAMPLE_FACTOR = 3
        private const val PHONE_AUDIO_FRAME_SAMPLES = 320
        private const val PHONE_AUDIO_FRAME_BYTES = PHONE_AUDIO_FRAME_SAMPLES * 2
        private const val PHONE_AUDIO_BUFFER_BYTES = 19_200
    }

}
