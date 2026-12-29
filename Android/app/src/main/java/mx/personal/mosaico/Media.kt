package mx.personal.mosaico

import java.io.File
import android.graphics.BitmapFactory
import android.graphics.*
import android.content.Intent
import android.widget.VideoView
import androidx.activity.compose.*
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.*
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.*
import androidx.core.content.FileProvider
import kotlinx.coroutines.*

fun aspect(file:File,mime:String):Float {
    if(!mime.startsWith("image/")) return 1.6f
    return runCatching {
        var ratio=1f
        ImageDecoder.decodeBitmap(ImageDecoder.createSource(file)){decoder,info,_->
            ratio=info.size.width.toFloat()/info.size.height
            decoder.setTargetSize(1,1)
        }.recycle()
        ratio.coerceIn(.1f,100f)
    }.getOrDefault(1f)
}

private fun preview(file:File,mime:String,limit:Int):Bitmap?=runCatching {
    if(mime.startsWith("video/")) {
        val retriever=android.media.MediaMetadataRetriever()
        try {
            retriever.setDataSource(file.path)
            retriever.getScaledFrameAtTime(0,android.media.MediaMetadataRetriever.OPTION_CLOSEST_SYNC,limit,limit)
        } finally {retriever.release()}
    } else if(mime.startsWith("image/")) ImageDecoder.decodeBitmap(ImageDecoder.createSource(file)){ decoder,info,_->
        decoder.setTargetSampleSize((maxOf(info.size.width,info.size.height)/limit).coerceAtLeast(1))
    } else null
}.getOrNull()
@Composable fun Thumb(s:Store,b:Item,limit:Int=600) {
    val bitmap by produceState<Bitmap?>(null,b.asset,limit) {
        value=withContext(Dispatchers.IO){preview(File(s.assets,b.asset),b.mime,limit)}
    }
    Box(Modifier.fillMaxSize(),contentAlignment=Alignment.Center) {
        bitmap?.let {Image(it.asImageBitmap(),b.text,Modifier.fillMaxSize())}
            ?:Icon(Icons.Default.InsertDriveFile,b.text,tint=red)
    }
}
@Suppress("DEPRECATION")
@Composable fun Viewer(s:Store,b:Item,close:()->Unit) {
    val ctx=LocalContext.current
    val file=File(s.assets,b.asset)
    val t=Language.current
    val gif=b.mime=="image/gif"
    var frame by remember {mutableIntStateOf(0)}
    var playing by remember {mutableStateOf(false)}
    var speed by remember {mutableFloatStateOf(1f)}
    var zoom by remember {mutableFloatStateOf(1f)}
    var x by remember {mutableFloatStateOf(0f)}
    var y by remember {mutableFloatStateOf(0f)}
    val frames by produceState<List<Int>>(emptyList(),file) {
        if(gif) try { value=withContext(Dispatchers.IO){file.inputStream().buffered().use(::durations)} }catch(e:Exception){s.report(e)}
    }
    val movie by produceState<Movie?>(null,file) {
        if(gif) value=withContext(Dispatchers.IO){Movie.decodeFile(file.path)}
    }
    val time=remember(frames){frames.runningFold(0,Int::plus)}
    val image by produceState<Bitmap?>(null,frame,movie,frames) {
        val m=movie?:return@produceState
        if(frames.isEmpty())return@produceState
        value=withContext(Dispatchers.Default){
            synchronized(m){
                m.setTime(time[frame]+1)
                Bitmap.createBitmap(m.width(),m.height(),Bitmap.Config.ARGB_8888).also {m.draw(android.graphics.Canvas(it),0f,0f)}
            }
        }
    }
    val scope=rememberCoroutineScope()
    val export=rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("image/png")){ uri->
        val bitmap=image
        if(uri!=null && bitmap!=null) scope.launch(Dispatchers.IO){
            try {requireNotNull(ctx.contentResolver.openOutputStream(uri)).use {check(bitmap.compress(Bitmap.CompressFormat.PNG,100,it))}}
            catch(e:Exception){s.report(e)}
        }
    }
    LaunchedEffect(playing,speed,frames) {
        while(playing && frames.isNotEmpty()) {
            delay((frames[frame]/speed).toLong().coerceAtLeast(10))
            frame=(frame+1)%frames.size
        }
    }
    Dialog(close,properties=DialogProperties(usePlatformDefaultWidth=false)){
        Surface(Modifier.fillMaxSize()) {
            Column(Modifier.safeDrawingPadding().padding(12.dp)) {
                Row(verticalAlignment=Alignment.CenterVertically){
                    Tool(Icons.Default.Close,t.back){close()}
                    Text(b.text,Modifier.weight(1f),maxLines=2)
                    Tool(Icons.Default.OpenInNew,t("Abrir con","Open with","打开方式")){
                        try {
                            val uri=FileProvider.getUriForFile(ctx,ctx.packageName+".files",file,b.text)
                            ctx.startActivity(Intent(Intent.ACTION_VIEW).setDataAndType(uri,b.mime).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                        } catch(e:Exception){close();s.report(e)}
                    }
                }
                Box(Modifier.weight(1f).fillMaxWidth(),contentAlignment=Alignment.Center) {
                    if(b.mime.startsWith("video/")) AndroidView(factory={context->
                        VideoView(context).apply {
                            setVideoPath(file.path)
                            setMediaController(android.widget.MediaController(context))
                            start()
                        }
                    },onRelease={it.stopPlayback()})
                    else Box(Modifier.fillMaxSize().pointerInput(Unit){
                        detectTransformGestures {_,pan,factor,_->
                            zoom=(zoom*factor).coerceIn(1f,10f)
                            x=if(zoom==1f)0f else x+pan.x
                            y=if(zoom==1f)0f else y+pan.y
                        }
                    }.graphicsLayer {scaleX=zoom;scaleY=zoom;translationX=x;translationY=y}) {
                        image?.let {Image(it.asImageBitmap(),b.text,Modifier.fillMaxSize())}?:Thumb(s,b,2048)
                    }
                }
                if(frames.isNotEmpty() && movie!=null) {
                    Text("${frame+1} / ${frames.size}    ${frames[frame]} ms",fontFamily=mono)
                    if(frames.size>1) Slider(frame.toFloat(),{playing=false;frame=it.toInt()},valueRange=0f..frames.lastIndex.toFloat())
                    Row(Modifier.horizontalScroll(rememberScrollState())) {
                        Tool(Icons.Default.SkipPrevious,"−1"){playing=false;frame=(frame+frames.lastIndex)%frames.size}
                        Tool(if(playing)Icons.Default.Pause else Icons.Default.PlayArrow,t("Reproducir","Play","播放")){playing=!playing}
                        Tool(Icons.Default.SkipNext,"+1"){playing=false;frame=(frame+1)%frames.size}
                        TextButton(onClick={speed=if(speed>=2f).25f else speed*2}){Text("$speed×")}
                        TextButton(onClick={playing=false;export.launch("Mosaico-${frame+1}.png")}){Text("PNG")}
                    }
                }
                Text("${b.mime} · ${file.length()/1024} KB",fontFamily=mono)
            }
        }
    }
}
