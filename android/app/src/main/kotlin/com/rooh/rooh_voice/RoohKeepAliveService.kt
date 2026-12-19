package com.rooh.rooh_voice

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.PowerManager
import android.os.ResultReceiver
import androidx.core.app.NotificationCompat

/**
 * خدمة خلفية تخلّي التطبيق عايش لما تنسدّ الشاشة أو تطلع من التطبيق.
 *
 * ليش موجودة؟
 * أندرويد يوقف التطبيقات بالخلفية ويقطع النت والمايك. الخدمة الأمامية
 * تخبر النظام «هاي شغلة يديرها المستخدم» فما يقتلها، ونمسك معها
 * Wakelock حتى ما ينام المعالج والمايك شغال.
 *
 * الإشعار:
 *   • دوسة عليه تفتح التطبيق وترجّعه للغرفة على طول.
 *   • فيه زر «خروج» ينهي الجلسة نهائياً.
 */
class RoohKeepAliveService : Service() {

    private var wakeLock: PowerManager.WakeLock? = null
    private var wifiLock: WifiManager.WifiLock? = null

    /** آخر نص وصلنا — نحتاجه لما نعيد بناء الإشعار. */
    private var lastTitle = "ملتقانا الصوتي"
    private var lastText = "متصل بالغرفة الصوتية"
    private var onMic = false
    private var projectionActive = false
    /** أنواع الخدمة الأمامية الحالية (مايك / مزامنة / مشاركة). */
    private var currentTypes = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        createChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // طلب إيقاف صريح (زر «خروج» بالإشعار).
        if (intent?.action == ACTION_STOP) {
            clearSavedAppState()
            stopForegroundCompat()
            stopSelf()
            // الزر يعني إنهاء التطبيق فعلياً، لا إبقاء Activity متصلة بالغرفة.
            android.os.Process.killProcess(android.os.Process.myPid())
            return START_NOT_STICKY
        }

        /* 6.59.72 «يطب ويطلع فوراً لحد ما يسوي ايقاف اجباري»: لمن النظام
         * يقتل التطبيق بالخلفية يرجّع هالخدمة (START_STICKY) بـintent فاضي،
         * وأندرويد 14+ يمنع خدمة «مايك» تبدي من الخلفية ← SecurityException
         * ← التطبيق ينهار، والنظام يرجّعها وينهار من جديد. وأي واحد يطب
         * البرنامج بهالوقت يطلع فوراً. هسه: ما نطلب المايك إلا إذا مسموح،
         * وكل شي بـtry، وإذا ما گدرنا نصير خدمة أمامية نوكف بهدوء. */
        val restartedBySystem = intent == null
        intent?.getStringExtra(EXTRA_TITLE)?.let { lastTitle = it }
        intent?.getStringExtra(EXTRA_TEXT)?.let { lastText = it }
        intent?.getBooleanExtra(EXTRA_ON_MIC, false)?.let { onMic = it }
        intent?.takeIf { it.hasExtra(EXTRA_PROJECTION_ACTIVE) }?.let {
            projectionActive = it.getBooleanExtra(EXTRA_PROJECTION_ACTIVE, false)
        }
        @Suppress("DEPRECATION")
        val readyReceiver = runCatching {
            intent?.getParcelableExtra<ResultReceiver>(EXTRA_READY_RECEIVER)
        }.getOrNull()

        val types = runCatching {
            goForeground(buildNotification(lastTitle, lastText), projectionActive, restartedBySystem)
        }.getOrDefault(-1)
        if (types < 0) {
            running = false
            instance = null
            runCatching { readyReceiver?.send(Activity.RESULT_CANCELED, Bundle()) }
            runCatching { stopForegroundCompat() }
            stopSelf()
            return START_NOT_STICKY
        }

        running = true
        instance = this
        currentTypes = types
        runCatching { acquireLocks() }
        val projectionOk = !projectionActive || Build.VERSION.SDK_INT < Build.VERSION_CODES.Q ||
            (types and ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION) != 0
        runCatching {
            readyReceiver?.send(if (projectionOk) Activity.RESULT_OK else Activity.RESULT_CANCELED, Bundle())
        }

        // لو النظام قتلنا نرجع نقوم — الجلسة تبقى شغالة.
        return START_STICKY
    }

    /** نحدّث نص الإشعار بس (بلا ما نرجّع نبدي الخدمة — أندرويد 12+ يمنع
     *  startForegroundService من الخلفية). */
    private fun refresh(title: String, text: String, mic: Boolean) {
        lastTitle = title
        lastText = text
        onMic = mic
        runCatching {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(NOTIF_ID, buildNotification(lastTitle, lastText))
        }
    }

    /** إزالة بطاقة التطبيق من Recents ليست مغادرة صريحة للغرفة. */
    override fun onTaskRemoved(rootIntent: Intent?) {
        // أبقِ foreground service والإشعار والأقفال وحالة SharedPreferences.
        // الإيقاف والمسح يحصلان فقط عبر ACTION_STOP (زر خروج) أو مغادرة Flutter.
        super.onTaskRemoved(rootIntent)
    }

    private fun clearSavedAppState() {
        try {
            getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                .edit()
                .putBoolean("flutter.rooh.inRoom", false)
                .putBoolean("flutter.rooh.micOn", false)
                .remove("flutter.rooh.roomId")
                .remove("flutter.rooh.roomName")
                .remove("flutter.rooh.roomCountry")
                .remove("flutter.rooh.roomCountryName")
                .remove("flutter.rooh.roomFlag")
                .remove("flutter.rooh.name")
                .remove("flutter.rooh.avatar")
                .commit()
        } catch (_: Throwable) {
        }
    }

    override fun onDestroy() {
        running = false
        if (instance === this) instance = null
        releaseLocks()
        super.onDestroy()
    }

    /* ----------------------------- الإشعار ----------------------------- */

    private fun createChannel() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        val channel = NotificationChannel(
            CHANNEL_ID,
            "الاتصال بالغرفة",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "يخلّي المايك والاتصال شغالين بالخلفية"
            setShowBadge(false)
            enableVibration(false)
            setSound(null, null)
        }
        manager.createNotificationChannel(channel)
    }

    private fun buildNotification(
        title: String,
        text: String,
        ended: Boolean = false,
    ): Notification {
        // نفتح التطبيق من الإشعار: نرجّع المهمة الموجودة قدّام، ولو
        // انمسحت نفتحها من جديد. بدون NEW_TASK ما يفتح على بعض الأجهزة.
        val open = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                action = Intent.ACTION_MAIN
                addCategory(Intent.CATEGORY_LAUNCHER)
                putExtra(EXTRA_FROM_NOTIFICATION, true)
                // أعد استخدام النشاط إذا بقي بالخلفية؛ وإذا انتهت المهمة
                // افتح البداية النظيفة (أو استأنف فقط إن كانت الجلسة حية).
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val stop = PendingIntent.getService(
            this,
            1,
            Intent(this, RoohKeepAliveService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle(title)
            .setContentText(text)
            .setSmallIcon(android.R.drawable.ic_btn_speak_now)
            .setContentIntent(open)
            .setAutoCancel(ended)
            .setOngoing(!ended)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
        if (!ended) {
            builder.addAction(android.R.drawable.ic_menu_close_clear_cancel, "خروج", stop)
        }
        return builder.build()
    }

    private fun stopForegroundCompat() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        releaseLocks()
    }

    private fun micAllowed(): Boolean =
        androidx.core.content.ContextCompat.checkSelfPermission(
            this, android.Manifest.permission.RECORD_AUDIO,
        ) == android.content.pm.PackageManager.PERMISSION_GRANTED

    /** الخدمة شغّالة بلا نوع «مايك» (رجعة النظام) والمايك هسه مسموح. */
    private fun needsMicUpgrade(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && micAllowed() &&
            (currentTypes and ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE) == 0

    /** يرجّع أنواع الخدمة اللي اشتغلت، أو -1 إذا ما گدرنا نصير خدمة أمامية.
     *  نجرّب من الأكمل للأبسط: (مايك + مشاركة) ← مايك ← مزامنة بيانات. */
    private fun goForeground(
        notification: Notification,
        projectionActive: Boolean,
        restartedBySystem: Boolean,
    ): Int {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return try {
                startForeground(NOTIF_ID, notification); 0
            } catch (_: Throwable) { -1 }
        }
        val mic = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        val sync = ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC
        val projection = ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION
        /* المايك من الخلفية (رجعة النظام) ممنوع بأندرويد 14+، وبلا صلاحية
         * المايك ممنوع دائماً. ومزامنة البيانات بأندرويد 15 إلها حد ٦ ساعات،
         * فما نضيفها إلا إذا ماكو مايك. */
        val useMic = micAllowed() && !restartedBySystem
        val base = if (useMic) mic else sync
        val candidates = ArrayList<Int>()
        if (projectionActive) candidates.add(base or projection)
        candidates.add(base)
        if (useMic) candidates.add(sync)
        for (types in candidates.distinct()) {
            try {
                startForeground(NOTIF_ID, notification, types)
                return types
            } catch (_: Throwable) {
                // نجرّب الأبسط.
            }
        }
        return -1
    }

    /* ----------------------------- الأقفال ----------------------------- */

    private fun acquireLocks() {
        if (wakeLock == null) {
            val power = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = power.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, LOCK_TAG).apply {
                setReferenceCounted(false)
                acquire()
            }
        }
        if (wifiLock == null) {
            try {
                val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                val mode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    WifiManager.WIFI_MODE_FULL_LOW_LATENCY
                } else {
                    @Suppress("DEPRECATION")
                    WifiManager.WIFI_MODE_FULL_HIGH_PERF
                }
                wifiLock = wifi.createWifiLock(mode, LOCK_TAG).apply {
                    setReferenceCounted(false)
                    acquire()
                }
            } catch (_: Throwable) {
                // بعض الأجهزة ما تسمح — نكمل بلا قفل واي فاي.
            }
        }
    }

    private fun releaseLocks() {
        try {
            wakeLock?.let { if (it.isHeld) it.release() }
        } catch (_: Throwable) {
        }
        try {
            wifiLock?.let { if (it.isHeld) it.release() }
        } catch (_: Throwable) {
        }
        wakeLock = null
        wifiLock = null
    }

    companion object {
        /** الخدمة شغالة هسه (حتى لو النظام قتل التطبيق ورجّعها START_STICKY). */
        @Volatile
        @JvmStatic
        var running = false

        /** الخدمة الحية (حتى نحدّث إشعارها بلا ما نرجّع نبديها). */
        @Volatile
        private var instance: RoohKeepAliveService? = null
        const val CHANNEL_ID = "rooh_call"
        const val NOTIF_ID = 4711
        const val ACTION_STOP = "com.rooh.rooh_voice.STOP_KEEPALIVE"
        const val EXTRA_FROM_NOTIFICATION = "rooh_from_notification"
        const val EXTRA_TITLE = "title"
        const val EXTRA_TEXT = "text"
        const val EXTRA_ON_MIC = "onMic"
        const val EXTRA_PROJECTION_ACTIVE = "projectionActive"
        const val EXTRA_READY_RECEIVER = "readyReceiver"
        private const val LOCK_TAG = "rooh:voice"

        /// نحدّث نص الإشعار بلا ما نرجّع نشغّل الخدمة من جديد.
        fun update(
            context: Context,
            title: String,
            text: String,
            onMic: Boolean = false,
            projectionActive: Boolean? = null,
            readyReceiver: ResultReceiver? = null,
        ) {
            // الخدمة شغّالة وما نحتاج نغيّر نوعها: نحدّث الإشعار بس.
            val live = instance
            if (running && live != null && projectionActive == null && readyReceiver == null &&
                !live.needsMicUpgrade()) {
                live.refresh(title, text, onMic)
                return
            }
            val intent = Intent(context, RoohKeepAliveService::class.java).apply {
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_TEXT, text)
                putExtra(EXTRA_ON_MIC, onMic)
                projectionActive?.let { putExtra(EXTRA_PROJECTION_ACTIVE, it) }
                readyReceiver?.let { putExtra(EXTRA_READY_RECEIVER, it) }
            }
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (_: Throwable) {
                // أندرويد 12+ من الخلفية: ما ننهار — نبلّغ اللي ينتظر بس.
                runCatching { readyReceiver?.send(Activity.RESULT_CANCELED, Bundle()) }
            }
        }
    }
}
