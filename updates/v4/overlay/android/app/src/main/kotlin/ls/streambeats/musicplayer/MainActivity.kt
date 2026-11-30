package ls.streambeats.musicplayer

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs

class MainActivity : AudioServiceActivity() {
    private lateinit var channel: MethodChannel
    private var root: LinearLayout? = null
    private var title: TextView? = null
    private var detail: TextView? = null
    private var lyric: TextView? = null
    private var progress: ProgressBar? = null
    private var controls: LinearLayout? = null
    private var play: TextView? = null
    private var params: WindowManager.LayoutParams? = null
    private var expanded = false
    private var foreground = true
    private var lastScale = 0.0
    private val wm by lazy { getSystemService(Context.WINDOW_SERVICE) as WindowManager }
    private fun dp(n: Float): Int = (n * resources.displayMetrics.density + .5f).toInt()
    private fun allowed() = Build.VERSION.SDK_INT >= 26 && Settings.canDrawOverlays(this)
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "yuuzmusik/island")
        channel.setMethodCallHandler { call, result ->
            when(call.method) {
                "allowed" -> result.success(allowed())
                "permission" -> {
                    if (Build.VERSION.SDK_INT >= 26) {
                        try { startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:" + packageName))) }
                        catch (_: Exception) {}
                    }
                    result.success(null)
                }
                "hide" -> { hide(); result.success(null) }
                "update" -> {
                    try {
                        val locked = (getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked
                        if (!allowed() || locked || foreground) hide()
                        else {
                            val scale = (call.argument<Number>("size")?.toDouble() ?: 1.0).coerceIn(.8,1.2)
                            if(root==null || lastScale != scale) { hide(); create(scale); lastScale=scale }
                            title?.text=call.argument<String>("title") ?: "YuuZMusik"
                            detail?.text=call.argument<String>("artist") ?: ""
                            lyric?.text=call.argument<String>("lyric") ?: ""
                            progress?.progress=call.argument<Number>("progress")?.toInt()?.coerceIn(0,1000) ?: 0
                            play?.text=if(call.argument<Boolean>("playing")==true) "Ⅱ" else "▶"
                            val bg=GradientDrawable().apply {
                                setColor(call.argument<Number>("color")?.toInt() ?: Color.BLACK)
                                cornerRadius=dp(24f).toFloat()
                                setStroke(dp(1f),0x66FFFFFF)
                            }
                            root?.background=bg
                        }
                    } catch (_: Exception) { hide() }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun onResume() { super.onResume(); foreground=true; hide() }
    override fun onPause() { foreground=false; super.onPause() }
    override fun onDestroy() { hide(); super.onDestroy() }
    private fun label(text: String, size: Float): TextView = TextView(this).apply {
        this.text=text; textSize=size; setTextColor(Color.WHITE); gravity=Gravity.CENTER
        setPadding(dp(8f),dp(5f),dp(8f),dp(5f))
    }
    private fun create(scale: Double) {
        if (Build.VERSION.SDK_INT < 26) return
        val box=LinearLayout(this).apply {
            orientation=LinearLayout.VERTICAL
            setPadding(dp(10f),dp(5f),dp(10f),dp(5f))
        }
        val top=label("YuuZMusik",13f).apply { maxLines=1; ellipsize=android.text.TextUtils.TruncateAt.END }
        title=top; box.addView(top)
        detail=label("",11f).apply { maxLines=1 }
        lyric=label("",14f).apply { maxLines=3;setTextColor(0xFFB6FF00.toInt()) }
        progress=ProgressBar(this,null,android.R.attr.progressBarStyleHorizontal).apply { max=1000 }
        val row=LinearLayout(this).apply { gravity=Gravity.CENTER; orientation=LinearLayout.HORIZONTAL }
        fun button(text: String, method: String): TextView = label(text,18f).apply {
            contentDescription=method
            setOnClickListener { channel.invokeMethod(method,null);if(method=="dismiss")hide() }
        }
        row.addView(button("‹","previous"))
        play=button("Ⅱ","toggle");row.addView(play)
        row.addView(button("›","next"));row.addView(button("×","dismiss")); controls=row
        box.addView(detail);box.addView(lyric);box.addView(progress);box.addView(row)
        val width=dp((250*scale).toFloat()).coerceAtMost(resources.displayMetrics.widthPixels-dp(12f))
        val lp=WindowManager.LayoutParams(width,WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT).apply {
                gravity=Gravity.TOP or Gravity.LEFT; x=(resources.displayMetrics.widthPixels-width)/2; y=dp(48f)
            }
        params=lp;root=box;expanded=false;renderExpanded()
        var sx=0f;var sy=0f;var ox=0;var oy=0;var moved=false
        top.setOnTouchListener { v,event ->
            when(event.actionMasked){
                MotionEvent.ACTION_DOWN->{sx=event.rawX;sy=event.rawY;ox=lp.x;oy=lp.y;moved=false;true}
                MotionEvent.ACTION_MOVE->{
                    val dx=event.rawX-sx;val dy=event.rawY-sy
                    if(abs(dx)>dp(6f)||abs(dy)>dp(6f))moved=true
                    if(moved){
                        lp.x=(ox+dx.toInt()).coerceIn(0,(resources.displayMetrics.widthPixels-width).coerceAtLeast(0))
                        lp.y=(oy+dy.toInt()).coerceIn(0,(resources.displayMetrics.heightPixels-box.height-dp(30f)).coerceAtLeast(0))
                        try{wm.updateViewLayout(box,lp)}catch(_:Exception){}
                    };true
                }
                MotionEvent.ACTION_UP->{if(!moved)v.performClick();true}
                else->false
            }
        }
        top.setOnClickListener {expanded=!expanded;renderExpanded()}
        wm.addView(box,lp)
    }
    private fun renderExpanded(){
        val v=if(expanded)View.VISIBLE else View.GONE
        detail?.visibility=v;lyric?.visibility=v;progress?.visibility=v;controls?.visibility=v
    }
    private fun hide(){
        root?.let { try{wm.removeViewImmediate(it)}catch(_:Exception){} }
        root=null;title=null;detail=null;lyric=null;progress=null;controls=null;play=null;params=null
    }
}
