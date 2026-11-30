package ls.streambeats.musicplayer

import android.app.KeyguardManager
import android.content.*
import android.graphics.*
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.view.*
import android.widget.*
import com.ryanheise.audioservice.MediaButtonReceiver
import java.net.URL
import java.util.concurrent.Executors

class YuuzFixedIsland(private val activity: MainActivity) {
    private val context=activity.applicationContext
    private val prefs=context.getSharedPreferences("yuuz_surfaces",Context.MODE_PRIVATE)
    private val wm=context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private val worker=Executors.newSingleThreadExecutor()
    private var root:LinearLayout?=null
    private var title:TextView?=null
    private var artist:TextView?=null
    private var lyric:TextView?=null
    private var wave:TextView?=null
    private var play:TextView?=null
    private var progress:ProgressBar?=null
    private var buttons:LinearLayout?=null
    private var cover:ImageView?=null
    private var params:WindowManager.LayoutParams?=null
    private var expanded=false
    private var scale=1.0
    private var lastCover=""
    private var cachedCover:Bitmap?=null
    private var registered=false
    var foreground=true
    private fun dp(n:Float):Int=(n*context.resources.displayMetrics.density+.5f).toInt()
    private fun allowed()=Build.VERSION.SDK_INT>=26 && Settings.canDrawOverlays(context)
    fun enabled()=allowed() && prefs.getBoolean("island_enabled",false)
    private val receiver=object:BroadcastReceiver(){
        override fun onReceive(c:Context?,i:Intent?){hide()}
    }
    init {
        try {
            val filter=IntentFilter(Intent.ACTION_SCREEN_OFF)
            if(Build.VERSION.SDK_INT>=33)context.registerReceiver(receiver,filter,Context.RECEIVER_NOT_EXPORTED)
            else context.registerReceiver(receiver,filter)
            registered=true
        }catch(_:Exception){}
    }
    fun setEnabled(v:Boolean):Boolean {
        if(v&&!allowed()){
            prefs.edit().putBoolean("island_enabled",false).apply()
            if(Build.VERSION.SDK_INT>=26)try{activity.startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,Uri.parse("package:"+context.packageName)))}catch(_:Exception){}
            return false
        }
        prefs.edit().putBoolean("island_enabled",v).apply()
        if(!v)hide()
        return v
    }
    fun update(name:String,creator:String,line:String,playing:Boolean,position:Int,artwork:String,color:Int,size:Double){
        val locked=(context.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked
        val interactive=(context.getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive
        if(!enabled()||foreground||locked||!interactive||name.isBlank()){hide();return}
        try{
            val newScale=size.coerceIn(.8,1.2)
            if(root==null){scale=newScale;create()}
            if(scale!=newScale){scale=newScale;resize()}
            title?.text=name;artist?.text=creator
            lyric?.text=line.ifBlank{"Lirik sinkron belum tersedia"}
            wave?.text=if(playing)"▂▅▇▃" else "▂▂▂▂"
            play?.text=if(playing)"Ⅱ" else "▶"
            progress?.progress=position.coerceIn(0,1000)
            root?.background=GradientDrawable().apply{
                setColor(color or Color.BLACK);cornerRadius=dp(28f).toFloat();setStroke(dp(1f),0x33FFFFFF)
            }
            loadCover(artwork)
        }catch(_:Exception){hide()}
    }
    private fun loadCover(uri:String){
        if(uri==lastCover){cachedCover?.let{cover?.setImageBitmap(it)};return}
        lastCover=uri;cachedCover=null;cover?.setImageResource(R.mipmap.ic_launcher)
        if(!uri.startsWith("https://"))return
        try{worker.execute{
            val bmp=try{
                val conn=URL(uri).openConnection().apply{connectTimeout=3500;readTimeout=3500}
                val bytes=conn.getInputStream().use{stream->
                    val out=java.io.ByteArrayOutputStream();val buf=ByteArray(8192);var total=0
                    while(true){val n=stream.read(buf);if(n<0)break;total+=n;if(total>2097152)throw IllegalStateException("Artwork too large");out.write(buf,0,n)}
                    out.toByteArray()
                }
                val bounds=BitmapFactory.Options().apply{inJustDecodeBounds=true}
                BitmapFactory.decodeByteArray(bytes,0,bytes.size,bounds)
                var sample=1
                while(bounds.outWidth/sample>256||bounds.outHeight/sample>256)sample*=2
                BitmapFactory.decodeByteArray(bytes,0,bytes.size,BitmapFactory.Options().apply{inSampleSize=sample})
            }catch(_:Exception){null}
            activity.runOnUiThread{if(lastCover==uri&&bmp!=null){cachedCover=bmp;cover?.setImageBitmap(bmp)}}
        }}catch(_:Exception){}
    }
    private fun label(value:String,size:Float)=TextView(context).apply{
        text=value;textSize=size;setTextColor(Color.WHITE);gravity=Gravity.CENTER_VERTICAL
        maxLines=1;ellipsize=android.text.TextUtils.TruncateAt.END
    }
    private fun media(key:Int){
        try{context.sendBroadcast(Intent(Intent.ACTION_MEDIA_BUTTON).setComponent(ComponentName(context,MediaButtonReceiver::class.java))
            .putExtra(Intent.EXTRA_KEY_EVENT,KeyEvent(KeyEvent.ACTION_DOWN,key)))}catch(_:Exception){}
    }
    private fun create(){
        if(Build.VERSION.SDK_INT<26)return
        val box=LinearLayout(context).apply{orientation=LinearLayout.VERTICAL;setPadding(dp(8f),dp(5f),dp(8f),dp(5f))}
        val top=LinearLayout(context).apply{orientation=LinearLayout.HORIZONTAL;gravity=Gravity.CENTER_VERTICAL}
        cover=ImageView(context).apply{
            setImageResource(R.mipmap.ic_launcher);scaleType=ImageView.ScaleType.CENTER_CROP
            background=GradientDrawable().apply{setColor(0xFF222222.toInt());cornerRadius=dp(8f).toFloat()};clipToOutline=true
        }
        top.addView(cover,LinearLayout.LayoutParams(dp(30f),dp(30f)))
        title=label("YuuZMusik",12f).apply{setPadding(dp(8f),0,dp(5f),0);setTypeface(null,Typeface.BOLD)}
        top.addView(title,LinearLayout.LayoutParams(0,dp(34f),1f))
        wave=label("▂▅▇▃",14f).apply{setTextColor(0xFFB6FF00.toInt())}
        top.addView(wave)
        top.setOnClickListener{expanded=!expanded;render()}
        top.contentDescription="Dynamic Island, ketuk untuk membuka atau menutup"
        box.addView(top)
        artist=label("",12f).apply{setTextColor(0xFFBBBBBB.toInt());setPadding(dp(8f),dp(5f),dp(8f),dp(3f))}
        box.addView(artist)
        lyric=label("",15f).apply{maxLines=3;setPadding(dp(8f),dp(6f),dp(8f),dp(7f));setTypeface(null,Typeface.BOLD)}
        box.addView(lyric)
        progress=ProgressBar(context,null,android.R.attr.progressBarStyleHorizontal).apply{max=1000}
        box.addView(progress,LinearLayout.LayoutParams(-1,dp(5f)))
        val row=LinearLayout(context).apply{orientation=LinearLayout.HORIZONTAL;gravity=Gravity.CENTER}
        fun button(text:String,desc:String,action:()->Unit)=label(text,23f).apply{gravity=Gravity.CENTER;contentDescription=desc;setOnClickListener{action()}}
        row.addView(button("‹","Lagu sebelumnya"){media(KeyEvent.KEYCODE_MEDIA_PREVIOUS)},LinearLayout.LayoutParams(0,dp(44f),1f))
        play=button("Ⅱ","Putar atau jeda"){media(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)}
        row.addView(play,LinearLayout.LayoutParams(0,dp(44f),1f))
        row.addView(button("›","Lagu berikutnya"){media(KeyEvent.KEYCODE_MEDIA_NEXT)},LinearLayout.LayoutParams(0,dp(44f),1f))
        row.addView(button("×","Tutup panel"){expanded=false;render()},LinearLayout.LayoutParams(0,dp(44f),1f))
        buttons=row;box.addView(row)
        expanded=false
        val lp=WindowManager.LayoutParams(width(),WindowManager.LayoutParams.WRAP_CONTENT,WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,PixelFormat.TRANSLUCENT).apply{
                gravity=Gravity.TOP or Gravity.CENTER_HORIZONTAL;x=0;y=dp(4f)
            }
        params=lp;root=box;render();wm.addView(box,lp)
    }
    private fun width():Int=dp(((if(expanded)340 else 190)*scale).toFloat()).coerceAtMost((context.resources.displayMetrics.widthPixels-dp(16f)).coerceAtLeast(dp(120f)))
    private fun resize(){
        val lp=params?:return
        lp.width=width();lp.gravity=Gravity.TOP or Gravity.CENTER_HORIZONTAL;lp.x=0;lp.y=dp(4f)
        root?.let{try{wm.updateViewLayout(it,lp)}catch(_:Exception){}}
    }
    private fun render(){
        val v=if(expanded)View.VISIBLE else View.GONE
        artist?.visibility=v;lyric?.visibility=v;progress?.visibility=v;buttons?.visibility=v
        title?.textSize=if(expanded)16f else 12f;resize()
    }
    fun hide(){
        root?.let{try{wm.removeViewImmediate(it)}catch(_:Exception){}}
        root=null;title=null;artist=null;lyric=null;wave=null;play=null;progress=null;buttons=null;cover=null;params=null;expanded=false
    }
    fun close(){hide();if(registered){try{context.unregisterReceiver(receiver)}catch(_:Exception){};registered=false};worker.shutdownNow()}
}
