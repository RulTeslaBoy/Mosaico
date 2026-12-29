package mx.personal.mosaico

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.geometry.Offset

import androidx.compose.ui.graphics.*
import androidx.compose.ui.input.pointer.*
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalView
import android.view.DragEvent
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.*
import kotlin.math.*

private fun Doc.fit(width:Float,height:Float):Doc {
    if(items.isEmpty()) return copy(cx=0f,cy=0f,zoom=1f)
    val left=items.minOf {it.x-it.extent(true)}
    val top=items.minOf {it.y-it.extent(false)}
    val right=items.maxOf {it.x+it.extent(true)}
    val bottom=items.maxOf {it.y+it.extent(false)}
    return copy(cx=(left+right)/2,cy=(top+bottom)/2,zoom=(.86f*min(width/(right-left),height/(bottom-top))).coerceIn(.01f,4f))
}
@Composable fun PreviewBoard(s:Store,d:Doc) {
    BoxWithConstraints(Modifier.fillMaxWidth().height(130.dp).clipToBounds()) {
        SurfaceItems(s,d.fit(maxWidth.value,maxHeight.value),emptySet(),null,null)
    }
}
@Composable private fun SurfaceItems(s:Store,d:Doc,selected:Set<String>,gx:Float?,gy:Float?) {
    val z=d.zoom
    val line=ink.copy(.23f)
    val accent=red
    BoxWithConstraints(Modifier.fillMaxSize().clipToBounds()) {
        val width=maxWidth.value
        val height=maxHeight.value
        fun sx(x:Float)=(x-d.cx)*z+width/2
        fun sy(y:Float)=(y-d.cy)*z+height/2
        Canvas(Modifier.fillMaxSize()) {
            val gap=24.dp.toPx()
            var x=(sx(0f)*density)%gap
            while(x<size.width){
                var y=(sy(0f)*density)%gap
                while(y<size.height){drawCircle(line,.85.dp.toPx(),Offset(x,y)); y+=gap}
                x+=gap
            }
            val byId=d.items.associateBy {it.id}
            fun center(b:Item)=Offset(sx(b.x)*density,sy(b.y)*density)
            for(b in d.items) for(id in b.links) byId[id]?.let {drawLine(accent,center(b),center(it),2.dp.toPx())}
            gx?.let {val p=sx(it)*density;drawLine(accent,Offset(p,0f),Offset(p,size.height),2f)}
            gy?.let {val p=sy(it)*density;drawLine(accent,Offset(0f,p),Offset(size.width,p),2f)}
        }
        for(b in d.items) key(b.id) {
            val x=sx(b.x)
            val y=sy(b.y)
            if(abs(x-width/2)<=width/2+b.extent(true)*z && abs(y-height/2)<=height/2+b.extent(false)*z) {
                val w=b.w*z
                val h=b.h*z
                val pick=b.id in selected
                Box(Modifier.offset {IntOffset(((x-w/2)*density).roundToInt(),((y-h/2)*density).roundToInt())}
                    .wrapContentSize(Alignment.TopStart,unbounded=true).requiredSize(w.dp,h.dp).graphicsLayer {rotationZ=b.angle}){
                    if(b.kind=="file") Thumb(s,b,canvas=true)
                    else Box(Modifier.fillMaxSize().background(paper).border(1.dp,line).clipToBounds().padding((8*z).dp)){
                        Text(b.text,fontSize=(b.size*z).sp,lineHeight=(b.size*1.2*z).sp)
                    }
                    if(pick) {
                        if(b.kind!="file") Box(Modifier.fillMaxSize().border(1.dp,accent))
                        if(!b.locked) {
                            for((anchor,dx,dy) in listOf(
                                Triple(Alignment.TopStart,-5,-5),Triple(Alignment.TopEnd,5,-5),
                                Triple(Alignment.BottomStart,-5,5),Triple(Alignment.BottomEnd,5,5))) {
                                Box(Modifier.align(anchor).offset(dx.dp,dy.dp).requiredSize(10.dp)
                                    .background(paper).border(1.5.dp,accent))
                            }
                            Box(Modifier.align(Alignment.TopCenter).offset(y=(-24).dp).requiredSize(1.dp,24.dp).background(accent))
                            Icon(Icons.Default.RotateRight,null,Modifier.align(Alignment.TopCenter).offset(y=(-48).dp)
                                .requiredSize(25.dp).background(paper).border(1.dp,accent).padding(2.dp),tint=accent)
                        } else Box(Modifier.fillMaxSize().border(1.dp,accent))
                    }
                }
            }
        }
    }
}
private fun Item.local(dx:Float,dy:Float):Offset {
    val r=Math.toRadians(angle.toDouble())
    return Offset((dx*cos(r)-dy*sin(r)).toFloat(),(dx*sin(r)+dy*cos(r)).toFloat())
}
@Composable fun Board(s:Store,d:Doc,back:()->Unit) {
    val t=Language.current
    var selected by remember { mutableStateOf(setOf<String>()) }
    var multiple by remember {mutableStateOf(false)}
    var magnet by remember {mutableStateOf(true)}
    var preview by remember {mutableStateOf<Doc?>(null)}
    var gx by remember {mutableStateOf<Float?>(null)}
    var gy by remember {mutableStateOf<Float?>(null)}
    var size by remember {mutableStateOf(IntSize.Zero)}
    var text by remember {mutableStateOf<Item?>(null)}
    var viewer by remember {mutableStateOf<Item?>(null)}
    var options by remember {mutableStateOf(false)}
    var deleting by remember {mutableStateOf(false)}
    val density=LocalDensity.current.density
    val shown=preview?:d
    val picked=shown.items.filter {it.id in selected}
    val focus=picked.lastOrNull()
    fun change(transform:(List<Item>)->List<Item>){s.edit(d.id){it.copy(items=transform(it.items))}}
    fun add(b:Item) {
        s.edit(d.id){doc->doc.copy(items=doc.items+b.copy(x=doc.cx,y=doc.cy))}
        selected=setOf(b.id)
    }
    fun visit(b:Item){ if(b.kind=="file")viewer=b else text=b }
    fun zoom(f:Float){s.edit(d.id){it.copy(zoom=(it.zoom*f).coerceIn(.05f,6f))}}
    val root=LocalView.current
    var topLeft by remember {mutableStateOf(Offset.Zero)}
    DisposableEffect(root,d.id) {
        root.setOnDragListener { _,event->
            when(event.action) {
                DragEvent.ACTION_DRAG_STARTED -> event.clipDescription?.let { it.hasMimeType("image/*") || it.hasMimeType("video/*") }==true
                DragEvent.ACTION_DROP -> {
                    val pos=Offset(event.x,event.y)-topLeft
                    if(pos.x !in 0f..size.width.toFloat() || pos.y !in 0f..size.height.toFloat()) false
                    else {
                        val permission=(root.context as? android.app.Activity)?.requestDragAndDropPermissions(event)
                        val clip=event.clipData
                        val pending=java.util.concurrent.atomic.AtomicInteger(1)
                        fun release(){if(pending.decrementAndGet()==0)permission?.release()}
                        for(i in 0 until clip.itemCount) {
                            val uri=clip.getItemAt(i).uri?:continue
                            if(uri.scheme!="content")continue
                            pending.incrementAndGet()
                            s.load(uri){item->
                                s.edit(d.id){doc->
                                    val dx=(pos.x-size.width/2f)/(density*doc.zoom)+i*20
                                    val dy=(pos.y-size.height/2f)/(density*doc.zoom)+i*20
                                    doc.copy(items=doc.items+item.copy(x=doc.cx+dx,y=doc.cy+dy))
                                }
                            }.invokeOnCompletion { root.post {release()} }
                        }
                        release()
                        true
                    }
                }
                else->true
            }
        }
        onDispose {root.setOnDragListener(null)}
    }
    val picker=rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()){uris->
        uris.forEach {s.load(it,::add)}
    }
    text?.let {b->Prompt(t.text,b.text,{text=null}){v->
        if(d.items.any {it.id==b.id}) change {rows->rows.map {if(it.id==b.id)it.copy(text=v) else it}}
        else add(b.copy(text=v))
    }}
    viewer?.let { Viewer(s,it){viewer=null} }
    if(deleting) Prompt(t("¿Eliminar objetos?","Delete objects?","删除对象？"),close={deleting=false}){
        change {list->list.filterNot {it.id in selected}.map {it.copy(links=it.links-selected)}}
        selected=emptySet()
    }
    Column(Modifier.fillMaxSize()) {
        Row(Modifier.padding(horizontal=5.dp),verticalAlignment=Alignment.CenterVertically){
            Tool(Icons.Default.ArrowBack,t.back){back()}
            Box(Modifier.weight(1f)){Title(s,d)}
            Tool(Icons.Default.SelectAll,t.select,multiple){multiple=!multiple;selected=emptySet()}
        }
        Box(Modifier.fillMaxWidth().weight(1f).onSizeChanged {size=it}.onGloballyPositioned {topLeft=it.positionInRoot()}
            .pointerInput(d.id,multiple,magnet){
                var lastTap=0L
                var lastId=""
                awaitEachGesture {
                    val down=awaitFirstDown()
                    val base=s.doc(d.id)?:return@awaitEachGesture
                    val origin=Offset(this.size.width/2f,this.size.height/2f)
                    val first=(down.position-origin)/(density*base.zoom)+Offset(base.cx,base.cy)
                    // Hit-test in the same rotated coordinate system used to render the handles.
                    var corner:Offset?=null
                    val handle=base.items.lastOrNull {b->
                        if(b.locked || b.id !in selected) false else {
                            val point=first-Offset(b.x,b.y)
                            val anchors=listOf(b.local(0f,-b.h/2-35.5f/base.zoom),
                                b.local(b.w/2,b.h/2),b.local(-b.w/2,b.h/2),
                                b.local(b.w/2,-b.h/2),b.local(-b.w/2,-b.h/2))
                            val near=anchors.minBy { (it-point).getDistanceSquared() }
                            corner=if(near==anchors.first())null else near
                            (near-point).getDistance()*base.zoom<16
                        }
                    }
                    val hit=handle?:base.items.lastOrNull {it.hit(first.x,first.y)}
                    val resize=corner!=null
                    val ids=if(hit==null) emptySet() else base.items.filter {it.id==hit.id || hit.group.isNotEmpty() && hit.group==it.group}.map {it.id}.toSet()
                    val moving=if(hit?.id in selected) selected else ids
                    var pinch=false
                    var drag=false
                    var draft=base
                    do {
                        val event=awaitPointerEvent()
                        val fingers=event.changes.filter {it.pressed}
                        if(fingers.size>=2){
                            if(!pinch){draft=base;selected=emptySet();gx=null;gy=null}
                            pinch=true
                            val c=event.calculateCentroid(useCurrent=false)
                            if(c.x.isFinite() && c.y.isFinite()) {
                                val scale=(draft.zoom*event.calculateZoom()).coerceIn(.05f,6f)
                                val offset=(c-origin)/density
                                val delta=offset/draft.zoom-(offset+event.calculatePan()/density)/scale
                                draft=draft.copy(cx=draft.cx+delta.x,cy=draft.cy+delta.y,zoom=scale)
                            }
                        } else if(!pinch && fingers.size==1) {
                            val pixels=fingers[0].position-down.position
                            if(pixels.getDistance()>viewConfiguration.touchSlop) drag=true
                            if(drag){
                                val diff=pixels/(density*base.zoom)
                                selected=moving
                                if(hit==null) draft=base.copy(cx=base.cx-diff.x,cy=base.cy-diff.y)
                                else if(handle!=null) {
                                    val center=Offset(handle.x,handle.y)
                                    val v=first-center
                                    val w=v+diff
                                    val diagonal=(corner?:Offset.Zero)*2f
                                    val ratio=1f+(diff.x*diagonal.x+diff.y*diagonal.y)/diagonal.getDistanceSquared().coerceAtLeast(.001f)
                                    val angle=Math.toDegrees((atan2(w.y,w.x)-atan2(v.y,v.x)).toDouble()).toFloat()
                                    val updated=if(resize) {
                                        val k=ratio.coerceIn(16f/max(handle.w,handle.h),2000f/max(handle.w,handle.h))
                                        val shift=diagonal*((k-1)/2)
                                        handle.copy(x=handle.x+shift.x,y=handle.y+shift.y,w=handle.w*k,h=handle.h*k)
                                    } else handle.copy(angle=(handle.angle+angle)%360)
                                    draft=base.copy(items=base.items.map {if(it.id==handle.id)updated else it})
                                } else if(!hit.locked) {
                                    val active=base.items.filter {it.id in moving && !it.locked}.map {it.copy(x=it.x+diff.x,y=it.y+diff.y)}
                                    val fixed=base.items.filterNot {it.id in moving}
                                    val x=if(magnet) alignment(active,fixed,true,6/base.zoom) else null
                                    val y=if(magnet) alignment(active,fixed,false,6/base.zoom) else null
                                    gx=x?.second;gy=y?.second
                                    val changed=active.associateBy {it.id}
                                    draft=base.copy(items=base.items.map {b->changed[b.id]?.let {it.copy(x=it.x+(x?.first?:0f),y=it.y+(y?.first?:0f))}?:b})
                                }
                            }
                        }
                        event.changes.forEach {it.consume()}
                        if(pinch || drag) preview=draft
                    } while(event.changes.any {it.pressed})
                    if(!pinch && !drag){
                        if(hit!=null && hit.id==lastId && down.uptimeMillis-lastTap<330) visit(hit)
                        selected=if(hit==null) emptySet() else if(!multiple) ids else if(hit.id in selected) selected-ids else selected+ids
                        lastTap=down.uptimeMillis;lastId=hit?.id.orEmpty()
                    } else if(draft!=base) s.edit(d.id){if(it==base)draft else it}
                    preview=null;gx=null;gy=null
                }
            }) {
            SurfaceItems(s,shown,selected,gx,gy)
        }
        HorizontalDivider()
        Row(Modifier.padding(horizontal=14.dp),verticalAlignment=Alignment.CenterVertically) {
            Box(Modifier.weight(1f)){
                Mark(if(picked.isEmpty()) t("Objetos","Objects","对象") else t("Selección","Selected","已选"),
                    if(picked.isEmpty()) shown.items.size else picked.size)
            }
            TextButton(onClick={magnet=!magnet}){
                Icon(Icons.Default.AlignHorizontalLeft,null)
                Text(if(magnet)t(" Magnético"," Snap"," 吸附") else t(" Libre"," Free"," 自由"),fontFamily=mono)
            }
        }
        Row(Modifier.fillMaxWidth().padding(horizontal=8.dp),verticalAlignment=Alignment.CenterVertically){
            Text(if(focus!=null)"${focus.w.roundToInt()} × ${focus.h.roundToInt()}  /  ${focus.angle.roundToInt()}°"
                else t("Toca para editar","Tap to edit","轻触编辑"),Modifier.weight(1f),fontFamily=mono,fontSize=12.sp)
            if(focus!=null) Box(Modifier.background(Color.White,CircleShape).border(1.dp,Color.LightGray,CircleShape)){
                Tool(if(picked.all {it.locked}) Icons.Default.Lock else Icons.Default.LockOpen,t("Bloquear o desbloquear","Toggle lock","锁定或解锁")){
                    val lock=!picked.all {it.locked}
                    change {list->list.map {if(it.id in selected)it.copy(locked=lock) else it}}
                }
            }
            History(s,d.id)
            Tool(Icons.Default.FitScreen,t("Encuadrar","Fit","适应")){s.edit(d.id){it.fit(size.width/density,size.height/density)}}
            Box {
                Tool(Icons.Default.Layers,t("Capas","Layers","图层")){options=true}
                DropdownMenu(options,{options=false}) {
                    @Composable fun entry(label:String,action:()->Unit){
                        DropdownMenuItem({Text(label)},{options=false;action()},enabled=focus!=null)
                    }
                    entry(t("Al frente","Bring forward","置顶")){change { it-picked.toSet()+picked }}
                    entry(t("Al fondo","Send back","置底")){change { picked+(it-picked.toSet()) }}
                    entry(t("Duplicar","Duplicate","复制")){
                        val copies=picked.map {it.copy(id=uid(),x=it.x+22,y=it.y+22,group="",links=emptySet(),locked=false)}
                        change {it+copies};selected=copies.map {it.id}.toSet()
                    }
                    entry(t("Agrupar / separar","Group / ungroup","组合或拆分")){
                        val group=if(picked.all {it.group.isNotEmpty()})"" else uid()
                        change {list->list.map {if(it.id in selected)it.copy(group=group) else it}}
                    }
                    if(picked.size==2) entry(t("Conectar / separar","Toggle link","连接或断开")){
                        val b=picked.last().id
                        change {list->list.map {if(it.id==picked.first().id)it.copy(links=if(b in it.links)it.links-b else it.links+b) else it}}
                    }
                    entry(t.delete){deleting=true}
                }
            }
        }
        Row(Modifier.fillMaxWidth().padding(horizontal=10.dp),verticalAlignment=Alignment.CenterVertically){
            Tool(Icons.Default.TextFields,t.text){text=Item()}
            Tool(Icons.Default.AddPhotoAlternate,t.file){picker.launch(arrayOf("image/*","video/*"))}
            Tool(Icons.Default.Theaters,t("Fotogramas","Frames","帧分析")){
                val gif=focus?.takeIf {it.mime=="image/gif"} ?: d.items.lastOrNull {it.mime=="image/gif"}
                if(gif!=null) visit(gif) else picker.launch(arrayOf("image/gif"))
            }
            Spacer(Modifier.weight(1f))
            Tool(Icons.Default.Remove,"−"){zoom(.8f)}
            Text("${(shown.zoom*100).roundToInt()}%",color=red,fontFamily=mono)
            Tool(Icons.Default.Add,"+"){zoom(1.25f)}
        }
    }
}
