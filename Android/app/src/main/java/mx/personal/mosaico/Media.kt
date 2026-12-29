package mx.personal.mosaico

import java.io.File
import androidx.compose.ui.draw.clipToBounds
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
        ratio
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
@Composable fun Thumb(s:Store,b:Item,limit:Int=600,canvas:Boolean=false) {
    val bitmap by produceState<Bitmap?>(null,b.asset,limit) {
        value=withContext(Dispatchers.IO){preview(File(s.assets,b.asset),b.mime,limit)}
    }
    Box(Modifier.fillMaxSize(),contentAlignment=Alignment.Center) {
        bitmap?.let {Image(it.asImageBitmap(),b.text,Modifier.fillMaxSize(),
            contentScale=if(canvas && b.mime.startsWith("image/")) androidx.compose.ui.layout.ContentScale.FillBounds
                else androidx.compose.ui.layout.ContentScale.Fit)}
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
    val image by produceState<Pair<Int,Bitmap>?>(null,frame,movie,frames) {
        val m=movie?:return@produceState
        if(frames.isEmpty())return@produceState
        value=withContext(Dispatchers.Default){frame to m.bitmapAt(time[frame]+1,2048)}
    }
    val scope=rememberCoroutineScope()
    var pending by androidx.compose.runtime.saveable.rememberSaveable {mutableIntStateOf(0)}
    fun output(index:Int,uri:android.net.Uri?) {
        val m=movie?:return
        scope.launch {
            try {
                val shared=withContext(Dispatchers.IO) {
                    val bitmap=m.bitmapAt(time[index]+1)
                    try {
                        val target=File(ctx.cacheDir,"frames/Mosaico-${b.asset.take(10)}-${index+1}.png")
                        if(uri==null) target.parentFile?.mkdirs()
                        val stream=if(uri==null)target.outputStream() else requireNotNull(ctx.contentResolver.openOutputStream(uri))
                        stream.use {check(bitmap.compress(Bitmap.CompressFormat.PNG,100,it))}
                        target
                    } finally {bitmap.recycle()}
                }
                if(uri==null) {
                    val shareUri=FileProvider.getUriForFile(ctx,ctx.packageName+".files",shared)
                    val send=Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM,shareUri)
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    ctx.startActivity(Intent.createChooser(send,null))
                }
            } catch(e:Exception){close();s.report(e)}
        }
    }
    val export=rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("image/png")){ uri->
        if(uri!=null) output(pending,uri)
    }
    LaunchedEffect(playing,speed,frames,image) {
        if(playing && frames.isNotEmpty() && image?.first==frame) {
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
                val m=movie
                val controls:@Composable ()->Unit={
                    if(frames.isNotEmpty() && m!=null) Analyzer(m,frames,time,frame,playing,speed,
                        seek={playing=false;frame=it.coerceIn(frames.indices)},toggle={playing=!playing},rate={speed=it},
                        extract={playing=false;pending=frame;export.launch("Mosaico-${frame+1}.png")},
                        share={playing=false;output(frame,null)})
                    else Text("${b.mime} · ${file.length()/1024} KB",fontFamily=mono)
                }
                val display:@Composable ()->Unit={
                Box(Modifier.fillMaxSize().clipToBounds(),contentAlignment=Alignment.Center) {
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
                        image?.let {Image(it.second.asImageBitmap(),b.text,Modifier.fillMaxSize())}?:Thumb(s,b,2048)
                    }
                }
                }
                BoxWithConstraints(Modifier.fillMaxSize()) {
                    val panelHeight=maxHeight*.63f
                    if(maxWidth>620.dp && gif) Row {
                        Box(Modifier.weight(1f)){display()}
                        Column(Modifier.width(330.dp).padding(start=12.dp).verticalScroll(rememberScrollState())){controls()}
                    } else Column {
                        Box(Modifier.weight(1f)){display()}
                        Column(Modifier.heightIn(max=panelHeight).verticalScroll(rememberScrollState())){controls()}
                    }
                }
            }
        }
    }
}
