package ls.streambeats.musicplayer

import android.Manifest
import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ClipData
import android.content.ComponentName
import android.content.Intent
import android.content.Context
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.AlarmClock
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : AudioServiceActivity() {
    private var pendingAudio: MethodChannel.Result? = null
    private val island by lazy { YuuzFixedIsland(this) }
    override fun onResume() { super.onResume(); island.foreground = true; island.hide() }
    override fun onPause() { island.foreground = false; super.onPause() }
    override fun onDestroy() { island.close(); super.onDestroy() }
    private val prefs get() = getSharedPreferences("yuuz_surfaces", MODE_PRIVATE)
    private val notifications get() = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    private val notifyId = 40421
    private val channelId = "yuuz_lock_lyrics"
    private fun notificationsAllowed(): Boolean =
        (Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) &&
        (Build.VERSION.SDK_INT < 24 || notifications.areNotificationsEnabled())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yuuzmusik/surfaces").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "islandEnabled" -> result.success(island.enabled())
                    "setIslandEnabled" -> result.success(island.setEnabled(call.arguments as? Boolean ?: false))
                    "islandPreset" -> result.success(prefs.getInt("island_preset",2))
                    "islandSize" -> result.success(prefs.getFloat("island_size",1f).toDouble())
                    "saveIslandStyle" -> {
                        val preset = (call.argument<Number>("preset")?.toInt() ?: 2).coerceIn(0,5)
                        val size = (call.argument<Number>("size")?.toDouble() ?: 1.0).coerceIn(0.8, 1.2)
                        prefs.edit().putInt("island_preset",preset).putFloat("island_size",size.toFloat()).apply()
                        result.success(null)
                    }
                    "hideIsland" -> { island.hide(); result.success(null) }
                    "updateIsland" -> {
                        island.update(call.argument<String>("title") ?: "", call.argument<String>("artist") ?: "",
                            call.argument<String>("line") ?: "", call.argument<Boolean>("playing") == true,
                            call.argument<Number>("progress")?.toInt() ?: 0, call.argument<String>("cover") ?: "",
                            call.argument<Number>("color")?.toInt() ?: android.graphics.Color.BLACK,
                            call.argument<Number>("size")?.toDouble() ?: 1.0,
                            call.argument<Number>("endColor")?.toInt() ?: android.graphics.Color.BLACK,
                            call.argument<Number>("elapsedMs")?.toLong() ?: 0L,
                            call.argument<Number>("durationMs")?.toLong() ?: 0L)
                        result.success(null)
                    }
                    "lyricsEnabled" -> result.success(prefs.getBoolean("lyrics_enabled", false) && notificationsAllowed())
                    "setLyricsEnabled" -> {
                        val enabled = call.arguments as? Boolean ?: false
                        if (enabled && !notificationsAllowed()) {
                            if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                                requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 404)
                            }
                            prefs.edit().putBoolean("lyrics_enabled", false).apply()
                            result.success(false)
                        } else {
                            prefs.edit().putBoolean("lyrics_enabled", enabled).apply()
                            if (!enabled) notifications.cancel(notifyId)
                            else publishNotification(prefs.getString("title","") ?: "", prefs.getString("line","") ?: "", prefs.getBoolean("playing",false))
                            result.success(enabled)
                        }
                    }
                    "publish" -> {
                        val title = call.argument<String>("title") ?: ""
                        val artist = call.argument<String>("artist") ?: ""
                        val line = call.argument<String>("line") ?: ""
                        val playing = call.argument<Boolean>("playing") == true
                        prefs.edit().putString("title", title).putString("artist", artist).putString("line", line).putBoolean("playing", playing).apply()
                        YuuzMusicWidget.refresh(this)
                        publishNotification(title,line,playing)
                        result.success(null)
                    }
                    "pinWidget" -> {
                        val manager = AppWidgetManager.getInstance(this)
                        if (Build.VERSION.SDK_INT >= 26 && manager.isRequestPinAppWidgetSupported) {
                            result.success(manager.requestPinAppWidget(ComponentName(this,YuuzMusicWidget::class.java),null,null))
                        } else result.success(false)
                    }
                    "pickAlarmAudio" -> {
                        if (pendingAudio != null) { result.success(null); return@setMethodCallHandler }
                        pendingAudio = result
                        try {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "audio/*"
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
                            }
                            startActivityForResult(intent, 405)
                        } catch (_: Exception) { pendingAudio = null; result.success(null) }
                    }
                    "setAlarm" -> {
                        val hour = call.argument<Int>("hour") ?: 7
                        val minute = call.argument<Int>("minute") ?: 0
                        val tone = call.argument<String>("tone")
                        if (hour !in 0..23 || minute !in 0..59) { result.success(false); return@setMethodCallHandler }
                        val intent = Intent(AlarmClock.ACTION_SET_ALARM).apply {
                            putExtra(AlarmClock.EXTRA_HOUR, hour)
                            putExtra(AlarmClock.EXTRA_MINUTES, minute)
                            putExtra(AlarmClock.EXTRA_MESSAGE, "YuuZMusik")
                            putExtra(AlarmClock.EXTRA_VIBRATE, call.argument<Boolean>("vibrate") == true)
                            putExtra(AlarmClock.EXTRA_SKIP_UI, false)
                            if (!tone.isNullOrBlank()) {
                                val uri = Uri.parse(tone)
                                if (uri.scheme == "content") {
                                    putExtra(AlarmClock.EXTRA_RINGTONE, uri.toString())
                                    clipData = ClipData.newRawUri("Alarm audio",uri)
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                            }
                        }
                        try { startActivity(intent); result.success(true) }
                        catch (_: Exception) { result.success(false) }
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) { result.success(null) }
        }
    }
    @Deprecated("Android activity result compatibility")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode,resultCode,data)
        if (requestCode == 405) {
            val uri = if (resultCode == Activity.RESULT_OK) data?.data else null
            if (uri != null) try { contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION) } catch (_: Exception) {}
            pendingAudio?.success(uri?.toString())
            pendingAudio = null
        }
    }

    private fun publishNotification(title:String,line:String,playing:Boolean) {
        if (!prefs.getBoolean("lyrics_enabled",false) || !notificationsAllowed() || !playing || line.isBlank()) {
            notifications.cancel(notifyId); return
        }
        if (Build.VERSION.SDK_INT >= 26) {
            val channel = NotificationChannel(channelId,"Lirik layar kunci",NotificationManager.IMPORTANCE_LOW).apply {
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                setSound(null,null)
                enableVibration(false)
            }
            notifications.createNotificationChannel(channel)
        }
        val open = PendingIntent.getActivity(this,70,Intent(this,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(this,channelId) else Notification.Builder(this)
        val notification = builder.setSmallIcon(android.R.drawable.ic_media_play)
            .setContentTitle(title.ifBlank { "YuuZMusik" })
            .setContentText(line).setStyle(Notification.BigTextStyle().bigText(line))
            .setVisibility(Notification.VISIBILITY_PUBLIC).setOnlyAlertOnce(true).setShowWhen(false)
            .setContentIntent(open).setPriority(Notification.PRIORITY_LOW).build()
        notifications.notify(notifyId,notification)
    }
}
