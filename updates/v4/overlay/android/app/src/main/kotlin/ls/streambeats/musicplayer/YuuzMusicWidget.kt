package ls.streambeats.musicplayer

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.KeyEvent
import android.widget.RemoteViews
import com.ryanheise.audioservice.MediaButtonReceiver

class YuuzMusicWidget : AppWidgetProvider() {
    override fun onUpdate(context:Context, manager:AppWidgetManager, ids:IntArray) {
        for (id in ids) manager.updateAppWidget(id, views(context))
    }
    companion object {
        private fun media(context:Context, key:Int):PendingIntent {
            val intent=Intent(Intent.ACTION_MEDIA_BUTTON).setComponent(ComponentName(context,MediaButtonReceiver::class.java))
                .putExtra(Intent.EXTRA_KEY_EVENT,KeyEvent(KeyEvent.ACTION_DOWN,key))
            return PendingIntent.getBroadcast(context,key,intent,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }
        private fun views(context:Context):RemoteViews {
            val p=context.getSharedPreferences("yuuz_surfaces",Context.MODE_PRIVATE)
            val title=p.getString("title","") ?: ""
            val playing=p.getBoolean("playing",false)
            return RemoteViews(context.packageName,R.layout.yuuz_music_widget).apply {
                setTextViewText(R.id.yuuz_title,title.ifBlank{"YuuZMusik"})
                setTextViewText(R.id.yuuz_artist,p.getString("artist","")?.ifBlank{"Buka aplikasi untuk memutar musik"} ?: "")
                setTextViewText(R.id.yuuz_line,p.getString("line","")?.ifBlank{"Lirik muncul saat tersedia"} ?: "")
                setImageViewResource(R.id.yuuz_play,if(playing) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play)
                setOnClickPendingIntent(R.id.yuuz_previous,media(context,KeyEvent.KEYCODE_MEDIA_PREVIOUS))
                setOnClickPendingIntent(R.id.yuuz_play,media(context,KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE))
                setOnClickPendingIntent(R.id.yuuz_next,media(context,KeyEvent.KEYCODE_MEDIA_NEXT))
                setOnClickPendingIntent(R.id.yuuz_open,PendingIntent.getActivity(context,71,Intent(context,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            }
        }
        fun refresh(context:Context) {
            val manager=AppWidgetManager.getInstance(context)
            val ids=manager.getAppWidgetIds(ComponentName(context,YuuzMusicWidget::class.java))
            if(ids.isNotEmpty()) manager.updateAppWidget(ids,views(context))
        }
    }
}
