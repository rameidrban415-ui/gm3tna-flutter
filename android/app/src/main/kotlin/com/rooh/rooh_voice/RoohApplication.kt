package com.rooh.rooh_voice

import android.app.Application
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

/**
 * محرّك Flutter يعيش وية عملية التطبيق نفسها، مو وية الشاشة.
 *
 * المستخدم: «اسحب التطبيق من التطبيقات النشطة وهو بالإشعار — يطير من
 * الغرفة». السبب: المحرّك (اللي بيه اتصال الغرفة والصوت) جان مربوط
 * بالشاشة، فلمن تنسحب الشاشة من الخلفية ينسد المحرّك وينقطع الاتصال، رغم
 * إن خدمة الإشعار بعدها شغالة.
 *
 * هسه المحرّك ينبني هنا مرة وحدة ويبقى طول ما العملية عايشة (خدمة الإشعار
 * تبقيها عايشة). الشاشة بس «تتصل» بيه وتنفصل عنه. وإذا النظام قتل العملية
 * ورجّع الخدمة، المحرّك يقوم وحده ويرجع للغرفة بلا ما تفتح الشاشة.
 */
class RoohApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        if (FlutterEngineCache.getInstance().get(ENGINE_ID) == null) {
            val engine = FlutterEngine(this)
            engine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint.createDefault(),
            )
            FlutterEngineCache.getInstance().put(ENGINE_ID, engine)
        }
    }

    companion object {
        const val ENGINE_ID = "rooh.room.session.engine"
    }
}
