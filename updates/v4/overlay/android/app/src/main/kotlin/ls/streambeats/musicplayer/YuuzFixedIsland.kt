package ls.streambeats.musicplayer

import android.app.KeyguardManager
import android.animation.ValueAnimator
import android.content.res.ColorStateList
import android.view.animation.PathInterpolator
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
    private var wave:WaveView?=null
    private var play:ImageView?=null
    private var animator:ValueAnimator?=null
    private var body:LinearLayout?=null
    private var coverRow:LinearLayout?=null
    private var shell:GradientDrawable?=null
    private var fraction=0f
    private var currentColor=Color.BLACK
    private var endColor=Color.BLACK
    private var elapsedLabel:TextView?=null
    private var remainingLabel:TextView?=null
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
    fun update(name:String,creator:String,line:String,playing:Boolean,position:Int,artwork:String,color:Int,size:Double,end:Int,elapsed:Long,duration:Long){
        val locked=(context.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked
        val interactive=(context.getSystemService(Context.POWER_SERVICE) as PowerManager).isInteractive
        if(!enabled()||foreground||locked||!interactive||name.isBlank()){hide();return}
        try{
            val newScale=size.coerceIn(.8,1.2)
            if(root==null){scale=newScale;create()}
            if(scale!=newScale){scale=newScale;resize()}
            title?.text=name;artist?.text=creator
            lyric?.let { val next=line.ifBlank{"Lirik sinkron belum tersedia"}; if(it.text.toString()!=next){it.text=next} }
            wave?.playing=playing
            play?.setImageResource(if(playing)android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play)
            progress?.progress=position.coerceIn(0,1000)
            if(currentColor!=color||endColor!=end){currentColor=color;endColor=end;applyGradient()}
            elapsedLabel?.text=time(elapsed)
            remainingLabel?.text=if(duration>0) "-"+time((duration-elapsed).coerceAtLeast(0L)) else "--:--"
            loadCover(artwork)
        }catch(_:Exception){hide()}
    }
    private fun time(ms:Long):String {
        val seconds=ms.coerceAtLeast(0L)/1000L
        return "${seconds/60}:"+ (seconds%60).toString().padStart(2,'0')
    }
    private fun applyGradient(){
        shell?.orientation=GradientDrawable.Orientation.TL_BR
        shell?.colors=intArrayOf(currentColor or Color.BLACK,endColor or Color.BLACK)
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
    private inner class WaveView:View(context){
        var playing=false
            set(value){if(field!=value){field=value;invalidate()}}
        private val paint=Paint(Paint.ANTI_ALIAS_FLAG).apply{color=Color.WHITE;strokeCap=Paint.Cap.ROUND}
        override fun onDraw(canvas:Canvas){
            super.onDraw(canvas)
            val t=android.os.SystemClock.uptimeMillis()/160.0
            val step=width/5f
            paint.strokeWidth=dp(2f).toFloat()
            for(i in 0..4){
                val amplitude=if(playing)(.28+.65*kotlin.math.abs(kotlin.math.sin(t+i*1.25))).toFloat() else .22f
                val h=height*amplitude*.55f
                val x=step*(i+.5f)
                canvas.drawLine(x,height/2f-h/2,x,height/2f+h/2,paint)
            }
            if(playing&&isShown)postInvalidateDelayed(75)
        }
    }
    private fun create(){
        if(Build.VERSION.SDK_INT<26)return
        val box=LinearLayout(context).apply{
            orientation=LinearLayout.VERTICAL;setPadding(dp(8f),dp(5f),dp(8f),dp(5f))
            clipChildren=true;clipToPadding=true;elevation=dp(6f).toFloat()
        }
        shell=GradientDrawable().apply{setColor(currentColor or Color.BLACK);cornerRadius=dp(24f).toFloat();setStroke(dp(1f),0x65FFFFFF)}
        applyGradient()
        box.background=shell
        val top=LinearLayout(context).apply{orientation=LinearLayout.HORIZONTAL;gravity=Gravity.CENTER_VERTICAL}
        coverRow=top
        cover=ImageView(context).apply{
            setImageResource(R.mipmap.ic_launcher);scaleType=ImageView.ScaleType.CENTER_CROP
            background=GradientDrawable().apply{setColor(0xFF222222.toInt());cornerRadius=dp(8f).toFloat()};clipToOutline=true
        }
        top.addView(cover,LinearLayout.LayoutParams(dp(28f),dp(28f)))
        val textStack=LinearLayout(context).apply{orientation=LinearLayout.VERTICAL;gravity=Gravity.CENTER_VERTICAL;setPadding(dp(8f),0,dp(6f),0)}
        title=label("YuuZMusik",11f).apply{setTypeface(null,Typeface.BOLD)}
        artist=label("",11f).apply{setTextColor(0xDDFFFFFF.toInt());visibility=View.GONE}
        textStack.addView(title);textStack.addView(artist)
        top.addView(textStack,LinearLayout.LayoutParams(0,-1,1f))
        wave=WaveView()
        top.addView(wave,LinearLayout.LayoutParams(dp(24f),dp(24f)))
        top.setOnClickListener{expanded=!expanded;animateIsland()}
        top.contentDescription="Dynamic Island, ketuk untuk membuka atau menutup"
        box.addView(top,LinearLayout.LayoutParams(-1,dp(34f)))
        val extra=LinearLayout(context).apply{orientation=LinearLayout.VERTICAL;setPadding(dp(4f),dp(3f),dp(4f),0);visibility=View.GONE;alpha=0f}
        body=extra
        lyric=label("",13f).apply{maxLines=2;gravity=Gravity.CENTER_VERTICAL;setTypeface(null,Typeface.BOLD)}
        extra.addView(lyric,LinearLayout.LayoutParams(-1,dp(32f)))
        progress=ProgressBar(context,null,android.R.attr.progressBarStyleHorizontal).apply{
            max=1000;progressTintList=ColorStateList.valueOf(Color.WHITE);progressBackgroundTintList=ColorStateList.valueOf(0x55FFFFFF)
        }
        val timing=LinearLayout(context).apply{orientation=LinearLayout.HORIZONTAL;gravity=Gravity.CENTER_VERTICAL}
        elapsedLabel=label("0:00",10f)
        remainingLabel=label("--:--",10f).apply{gravity=Gravity.END or Gravity.CENTER_VERTICAL}
        timing.addView(elapsedLabel,LinearLayout.LayoutParams(dp(40f),dp(20f)))
        timing.addView(progress,LinearLayout.LayoutParams(0,dp(3f),1f))
        timing.addView(remainingLabel,LinearLayout.LayoutParams(dp(45f),dp(20f)))
        extra.addView(timing)
        val row=LinearLayout(context).apply{orientation=LinearLayout.HORIZONTAL;gravity=Gravity.CENTER}
        fun button(icon:Int,desc:String,action:()->Unit)=ImageView(context).apply{
            setImageResource(icon);setColorFilter(Color.WHITE);scaleType=ImageView.ScaleType.CENTER_INSIDE
            setPadding(dp(8f),dp(7f),dp(8f),dp(7f));contentDescription=desc;setOnClickListener{action()}
        }
        row.addView(button(android.R.drawable.ic_media_previous,"Lagu sebelumnya"){media(KeyEvent.KEYCODE_MEDIA_PREVIOUS)},LinearLayout.LayoutParams(0,dp(38f),1f))
        play=button(android.R.drawable.ic_media_play,"Putar atau jeda"){media(KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE)}
        row.addView(play,LinearLayout.LayoutParams(0,dp(38f),1f))
        row.addView(button(android.R.drawable.ic_media_next,"Lagu berikutnya"){media(KeyEvent.KEYCODE_MEDIA_NEXT)},LinearLayout.LayoutParams(0,dp(38f),1f))
        row.addView(button(android.R.drawable.ic_menu_close_clear_cancel,"Tutup panel"){expanded=false;animateIsland()},LinearLayout.LayoutParams(0,dp(38f),1f))
        buttons=row;extra.addView(row);box.addView(extra)
        expanded=false;fraction=0f
        val lp=WindowManager.LayoutParams(width(0f),height(0f),WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,PixelFormat.TRANSLUCENT).apply{
                gravity=Gravity.TOP or Gravity.CENTER_HORIZONTAL;x=0;y=dp(4f)
            }
        params=lp;root=box;wm.addView(box,lp)
        box.alpha=0f;box.animate().alpha(1f).setDuration(170).start()
    }
    private fun width(f:Float):Int {
        val available=(context.resources.displayMetrics.widthPixels-dp(20f)).coerceAtLeast(dp(120f))
        return dp(((176f+144f*f)*scale).toFloat()).coerceAtMost(available)
    }
    private fun height(f:Float)=dp(44f+120f*f)
    private fun resize(){
        val lp=params?:return
        lp.width=width(fraction);lp.height=height(fraction)
        lp.gravity=Gravity.TOP or Gravity.CENTER_HORIZONTAL;lp.x=0;lp.y=dp(4f)
        root?.let{try{wm.updateViewLayout(it,lp)}catch(_:Exception){}}
    }
    private fun animateIsland(){
        animator?.cancel()
        val target=if(expanded)1f else 0f
        if(expanded){body?.visibility=View.VISIBLE;artist?.visibility=View.VISIBLE}
        animator=ValueAnimator.ofFloat(fraction,target).apply{
            duration=if(expanded)360L else 280L
            interpolator=PathInterpolator(.2f,.8f,.2f,1f)
            addUpdateListener{
                fraction=it.animatedValue as Float
                title?.textSize=11f+3f*fraction
                val artSize=dp(28f+10f*fraction)
                cover?.let{v->v.layoutParams=v.layoutParams.apply{width=artSize;height=artSize}}
                coverRow?.let{v->v.layoutParams=v.layoutParams.apply{height=dp(34f+10f*fraction)}}
                body?.alpha=((fraction-.22f)/.78f).coerceIn(0f,1f)
                artist?.alpha=body?.alpha?:0f
                shell?.cornerRadius=dp(24f+8f*fraction).toFloat()
                resize()
                if(fraction==0f&&!expanded){body?.visibility=View.GONE;artist?.visibility=View.GONE}
            }
            start()
        }
    }
    fun hide(){
        animator?.cancel();animator=null
        root?.let{it.animate().cancel();try{wm.removeViewImmediate(it)}catch(_:Exception){}}
        root=null;title=null;artist=null;lyric=null;wave=null;play=null;progress=null;buttons=null;cover=null;params=null
        body=null;coverRow=null;shell=null;elapsedLabel=null;remainingLabel=null;expanded=false;fraction=0f
    }
    fun close(){hide();if(registered){try{context.unregisterReceiver(receiver)}catch(_:Exception){};registered=false};worker.shutdownNow()}
}
