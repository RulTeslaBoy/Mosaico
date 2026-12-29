@file:Suppress("DEPRECATION")
package mx.personal.mosaico

import android.graphics.Bitmap
import android.graphics.Movie
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.semantics.*
import androidx.compose.ui.unit.*
import kotlinx.coroutines.*
import kotlin.math.*

// Movie has a mutable playhead. Seek and copy the pixels in the same critical section.
fun Movie.bitmapAt(ms:Int,limit:Int=Int.MAX_VALUE):Bitmap=synchronized(this){
    val scale=min(1f,limit.toFloat()/max(width(),height()))
    val bitmap=Bitmap.createBitmap(max(1,(width()*scale).roundToInt()),max(1,(height()*scale).roundToInt()),Bitmap.Config.ARGB_8888)
    val surface=android.graphics.Canvas(bitmap)
    surface.scale(scale,scale)
    setTime(ms)
    draw(surface,0f,0f)
    bitmap
}

@Composable fun Analyzer(movie:Movie,delays:List<Int>,time:List<Int>,frame:Int,playing:Boolean,speed:Float,
    seek:(Int)->Unit,toggle:()->Unit,rate:(Float)->Unit,extract:()->Unit,share:()->Unit) {
    val t=Language.current
    val list=rememberLazyListState()
    val label=t("Fotograma","Frame","帧")
    val cell=with(LocalDensity.current){54.dp.roundToPx()}
    LaunchedEffect(playing,frame) {
        if(!playing) {
            val offset=((list.layoutInfo.viewportSize.width-cell)/2).coerceAtLeast(0)
            list.scrollToItem(frame,-offset)
        }
    }
    Column(Modifier.fillMaxWidth()) {
        Row(verticalAlignment=Alignment.CenterVertically) {
            Box(Modifier.weight(1f)){Mark(t("de ","of ","共 ")+delays.size,frame+1)}
            Text("  ${movie.width()} × ${movie.height()} px",fontFamily=mono,fontSize=12.sp)
        }
        LazyRow(state=list,horizontalArrangement=Arrangement.spacedBy(6.dp)) {
            items(delays.size) { i->
                val thumb by produceState<Bitmap?>(null,movie,i) {
                    value=withContext(Dispatchers.Default){movie.bitmapAt(time[i]+1,144)}
                }
                val active=i==frame
                val shape=RoundedCornerShape(5.dp)
                Column(Modifier.width(54.dp).clickable {seek(i)}.semantics { contentDescription="$label ${i+1}";selected=active },
                    horizontalAlignment=Alignment.CenterHorizontally) {
                    Box(Modifier.size(54.dp,44.dp).clip(shape).background(ink.copy(.075f))
                        .then(if(active)Modifier.border(2.dp,red,shape) else Modifier)) {
                        thumb?.let {Image(it.asImageBitmap(),null,Modifier.fillMaxSize().padding(2.dp))}
                    }
                    Text((i+1).toString().padStart(2,'0'),fontFamily=mono,fontSize=11.sp,color=if(active)red else ink)
                }
            }
        }
        if(delays.size>1) Slider(frame.toFloat(),{seek(it.roundToInt())},
            Modifier.semantics {contentDescription=label},valueRange=0f..delays.lastIndex.toFloat())
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {
            Text("%.2f / %.2f s".format(time[frame]/1000.0,time.last()/1000.0),fontFamily=mono,fontSize=12.sp)
            Text("${delays[frame]} ms",fontFamily=mono,fontSize=12.sp)
        }
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceBetween) {
            Tool(Icons.Default.SkipPrevious,t("Primer fotograma","First frame","第一帧")){seek(0)}
            Tool(Icons.Default.ChevronLeft,t("Fotograma anterior","Previous frame","上一帧")){seek(frame-1)}
            Tool(if(playing) Icons.Default.Pause else Icons.Default.PlayArrow,
                if(playing)t("Pausa","Pause","暂停") else t("Reproducir","Play","播放"),click=toggle)
            Tool(Icons.Default.ChevronRight,t("Fotograma siguiente","Next frame","下一帧")){seek(frame+1)}
            Tool(Icons.Default.SkipNext,t("Último fotograma","Last frame","最后一帧")){seek(delays.lastIndex)}
        }
        Row(Modifier.fillMaxWidth().border(1.dp,ink.copy(.3f))) {
            listOf(.25f,.5f,1f,2f).forEach {v->
                Box(Modifier.weight(1f).height(44.dp).background(if(v==speed)ink else paper)
                    .clickable {rate(v)}.semantics {selected=v==speed},contentAlignment=Alignment.Center) {
                    Text(v.toString().removeSuffix(".0")+"×",fontFamily=mono,color=if(v==speed)paper else ink)
                }
            }
        }
        Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceEvenly) {
            TextButton(onClick=extract){Icon(Icons.Default.SaveAlt,null); Text(t(" Extraer PNG"," Export PNG"," 导出 PNG"))}
            TextButton(onClick=share){Icon(Icons.Default.Share,null); Text(t(" Compartir"," Share"," 分享"))}
        }
    }
}
