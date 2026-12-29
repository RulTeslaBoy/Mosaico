package mx.personal.mosaico

import androidx.activity.compose.BackHandler
import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.*
import androidx.compose.ui.*
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.*
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.*
import androidx.compose.ui.platform.LocalContext
import java.time.*
import java.time.format.DateTimeFormatter

class Words(val lang:Int) {
    operator fun invoke(es:String,en:String,zh:String)=when(lang){1->en;2->zh;else->es}
    val note=invoke("Nueva nota","New note","新建笔记")
    val board=invoke("Nuevo lienzo","New canvas","新建画布")
    val project=invoke("Nuevo proyecto","New project","新建项目")
    val back=invoke("Volver","Back","返回")
    val delete=invoke("Eliminar","Delete","删除")
    val cancel=invoke("Cancelar","Cancel","取消")
    val done=invoke("Listo","Done","完成")
    val text=invoke("Texto","Text","文本")
    val file=invoke("Fotos y archivos","Photos and files","照片与文件")
    val select=invoke("Seleccionar","Select","选择")
    val all=invoke("Todos","All","全部")
    val settings=invoke("Configuración","Settings","设置")
    val empty=invoke("Sin elementos","No items","暂无内容")
}
val Language=staticCompositionLocalOf { Words(0) }
val red:Color @Composable get()=MaterialTheme.colorScheme.primary
val ink:Color @Composable get()=MaterialTheme.colorScheme.onSurface
val paper:Color @Composable get()=MaterialTheme.colorScheme.surface
val mono=FontFamily.Monospace
@Composable fun Tool(icon:ImageVector,label:String,active:Boolean=false,click:()->Unit) {
    IconButton(onClick=click,modifier=Modifier.size(48.dp).background(if(active) red else Color.Transparent,CircleShape)) {
        Icon(icon,label,tint=if(active) Color.White else red)
    }
}
@Composable fun Mark(title:String,n:Int) {
    Row(Modifier.fillMaxWidth().padding(vertical=14.dp),verticalAlignment=Alignment.CenterVertically) {
        Text(n.toString().padStart(2,'0'),Modifier.background(red).padding(8.dp,3.dp),Color.White,fontFamily=mono,fontWeight=FontWeight.Bold)
        Text(title.uppercase(),Modifier.padding(horizontal=10.dp).widthIn(max=200.dp),fontFamily=mono,fontSize=13.sp,fontWeight=FontWeight.Bold,letterSpacing=1.6.sp)
        HorizontalDivider(Modifier.weight(1f),color=ink)
        Text(" ///",color=red,fontWeight=FontWeight.Black)
    }
}
@Composable fun Heading(title:String) {
    Text(title,Modifier.padding(vertical=8.dp),fontWeight=FontWeight.Black,fontSize=34.sp,lineHeight=39.sp)
}
@Composable fun Prompt(title:String,initial:String?=null,close:()->Unit,accept:(String)->Unit) {
    val t=Language.current
    var value by remember { mutableStateOf(initial.orEmpty()) }
    AlertDialog(onDismissRequest=close,title={Text(title)},text={
        if(initial!=null) OutlinedTextField(value,{value=it})
    },confirmButton={TextButton(onClick={accept(value.trim()); close()},enabled=initial==null || value.isNotBlank()){
        Text(if(initial==null) t.delete else t.done)
    }},dismissButton={TextButton(onClick=close){Text(t.cancel)}})
}
@Composable fun App(s:Store) {
    val lib=s.data
    val dark=when(lib?.theme){1->false;2->true;else->isSystemInDarkTheme()}
    val colors=if(dark) darkColorScheme(primary=Color(0xFFFF6662),surface=Color(0xFF101010),onSurface=Color.White)
        else lightColorScheme(primary=Color(0xFFBF2825),surface=Color.White,onSurface=Color.Black)
    val t=remember(lib?.lang){Words(lib?.lang?:0)}
    MaterialTheme(colorScheme=colors) {
        CompositionLocalProvider(Language provides t) {
            Surface(Modifier.fillMaxSize()) {
                Box(Modifier.safeDrawingPadding().imePadding()) {
                    if(lib!=null) Routes(s,lib) else Image(painterResource(R.drawable.star),"Mosaico",Modifier.size(100.dp).align(Alignment.Center))
                    s.error?.let { message ->
                        AlertDialog(onDismissRequest={s.error=null},text={Text(message)},confirmButton={
                            TextButton(onClick={s.error=null}){Text(t.done)}
                        })
                    }
                }
            }
        }
    }
}
@Composable private fun Routes(s:Store,lib:Library) {
    var stack by rememberSaveable { mutableStateOf(listOf("home")) }
    val holder=rememberSaveableStateHolder()
    val route=stack.last()
    val d=s.doc(route)
    val t=Language.current
    fun pop() { if(stack.size>1) stack=stack.dropLast(1) }
    fun open(id:String) { stack=stack+id }
    BackHandler(stack.size>1){pop()}
    holder.SaveableStateProvider(route) {
        when {
            route=="settings" -> Column(Modifier.padding(horizontal=18.dp).verticalScroll(rememberScrollState())) {
                Tool(Icons.Default.ArrowBack,t.back){pop()}
                Heading(t.settings)
                Mark(t("Idioma","Language","语言"),3)
                listOf("Español","English","简体中文").forEachIndexed { i,v->
                    ListItem(headlineContent={Text(v)},leadingContent={RadioButton(lib.lang==i,null)},modifier=Modifier.clickable{s.save(lib.copy(lang=i))})
                }
                Mark(t("Tema","Theme","外观"),3)
                listOf(t("Sistema","System","跟随系统"),t("Claro","Light","浅色"),t("Oscuro","Dark","深色")).forEachIndexed { i,v->
                    ListItem(headlineContent={Text(v)},leadingContent={RadioButton(lib.theme==i,null)},modifier=Modifier.clickable{s.save(lib.copy(theme=i))})
                }
                Transfer(s)
            }
            d?.kind=="note" -> Editor(s,d,::pop,::open)
            d?.kind=="board" -> Board(s,d,::pop)
            else -> LibraryScreen(s,lib,d,::pop,::open)
        }
    }
}
@Composable fun Add(t:Words,project:Boolean,create:(String)->Unit) {
    var menu by remember { mutableStateOf(false) }
    Box {
        Tool(Icons.Default.AddCircle,t("Crear","Create","新建")){menu=true}
        DropdownMenu(menu,{menu=false}) {
            fun choose(kind:String){menu=false; create(kind)}
            DropdownMenuItem({Text(t.note)},{choose("note")},leadingIcon={Icon(Icons.Default.NoteAdd,null,tint=red)})
            DropdownMenuItem({Text(t.board)},{choose("board")},leadingIcon={Icon(Icons.Default.CropFree,null,tint=red)})
            if(project) DropdownMenuItem({Text(t.project)},{choose("project")},leadingIcon={Icon(Icons.Default.CreateNewFolder,null,tint=red)})
        }
    }
}
private fun day(time:Long)=Instant.ofEpochMilli(time).atZone(ZoneId.systemDefault()).toLocalDate()
@OptIn(ExperimentalFoundationApi::class)
@Composable private fun LibraryScreen(s:Store,lib:Library,project:Doc?,back:()->Unit,open:(String)->Unit) {
    val t=Language.current
    var filter by rememberSaveable {mutableStateOf("")}
    var query by rememberSaveable {mutableStateOf("")}
    var dates by rememberSaveable {mutableStateOf(false)}
    var start by rememberSaveable {mutableStateOf("")}
    var end by rememberSaveable {mutableStateOf("")}
    var create by remember {mutableStateOf(false)}
    var selecting by remember {mutableStateOf(false)}
    var chosen by remember {mutableStateOf(setOf<String>())}
    var confirm by remember {mutableStateOf(false)}
    var deleting by remember {mutableStateOf<Doc?>(null)}
    var moving by remember {mutableStateOf<Doc?>(null)}
    val projects=lib.docs.filter {it.kind=="project"}
    val parent=project?.id?:filter
    val docs=lib.docs.filter { it.kind!="project" && (parent.isEmpty() || parent==it.parent) }
        .filter { d->
            val date=day(d.modified).toString()
            (start.isEmpty() || date>=start) && (end.isEmpty() || date<=end) &&
                query.split(" ").all { term-> d.title.contains(term,true) || d.items.any { it.text.contains(term,true) } }
        }.sortedByDescending {it.modified}
    fun pick(id:String) { chosen=if(id in chosen) chosen-id else chosen+id }
    fun reset(){selecting=false; chosen=emptySet()}
    BackHandler(selecting){reset()}
    if(create) Prompt(t.project,"",{create=false}){filter=s.add(Doc(kind="project",title=it))}
    if(confirm) Prompt(t("¿Eliminar selección?","Delete selection?","删除所选内容？"),close={confirm=false}){
        s.remove(chosen);reset()
    }
    deleting?.let { target->
        AlertDialog(onDismissRequest={deleting=null},title={Text(target.title)},text={Column{
            listOf(false,true).forEach { content->
                TextButton(onClick={
                    if(content){chosen=setOf(target.id);confirm=true} else s.remove(setOf(target.id),false)
                    filter="";deleting=null
                }){Text(if(content)t("Borrar proyecto y contenido","Delete project and contents","删除项目及内容") else t("Borrar solo proyecto","Delete project only","仅删除项目"))}
            }
        }},confirmButton={TextButton(onClick={deleting=null}){Text(t.cancel)}})
    }
    moving?.let { target->
        AlertDialog(onDismissRequest={moving=null},title={Text(target.title)},text={Column(Modifier.verticalScroll(rememberScrollState())){
            (listOf(Doc(id="",kind="",title=t("Sin proyecto","Unfiled","未分类")))+projects).forEach { p->
                TextButton(onClick={s.edit(target.id){it.copy(parent=p.id)};moving=null}){Text(p.title)}
            }
            TextButton(onClick={chosen=setOf(target.id);confirm=true; moving=null}){Text(t.delete)}
        }},confirmButton={TextButton(onClick={moving=null}){Text(t.cancel)}})
    }
    BoxWithConstraints(Modifier.fillMaxSize(),contentAlignment=Alignment.TopCenter) {
        val columns=if(maxWidth>760.dp) 2 else 1
        Column(Modifier.widthIn(max=1160.dp).fillMaxWidth().padding(horizontal=18.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                if(project==null) Tool(Icons.Default.Settings,t.settings){open("settings")} else Tool(Icons.Default.ArrowBack,t.back){back()}
                Spacer(Modifier.weight(1f))
                if(project!=null) TextButton(onClick={if(selecting)reset() else selecting=true}){Text(if(selecting)t.done else t.select)}
                if(selecting) {
                    if(chosen.isNotEmpty()) Tool(Icons.Default.Delete,t.delete){confirm=true}
                } else Add(t,project==null){kind->
                    if(kind=="project") create=true else {
                        val note=kind=="note"
                        open(s.add(Doc(kind=kind,title=if(note)t.note else t.board,parent=parent,items=if(note) listOf(Item()) else emptyList())))
                    }
                }
            }
            LazyColumn(Modifier.fillMaxSize()) {
                item { Heading(project?.title?:"Mosaico") }
                if(project==null) item {
                    OutlinedTextField(query,{query=it},Modifier.fillMaxWidth(),placeholder={Text(t("Buscar por palabras","Search by words","搜索关键词"))},
                        singleLine=true,shape=RectangleShape,leadingIcon={Icon(Icons.Default.Search,null)},
                        trailingIcon={Tool(Icons.Default.Tune,t("Fechas","Dates","日期"),dates){dates=!dates}})
                    if(dates) {
                        val ctx=LocalContext.current
                        Row(Modifier.horizontalScroll(rememberScrollState())) {
                            listOf(start.ifEmpty {t("Desde","From","从")},end.ifEmpty {t("Hasta","To","至")}).forEachIndexed { i,label->
                                TextButton(onClick={
                                    val now=LocalDate.now()
                                    android.app.DatePickerDialog(ctx,{_,y,m,day->
                                        val value=LocalDate.of(y,m+1,day).toString()
                                        if(i==0) start=value else end=value
                                    },now.year,now.monthValue-1,now.dayOfMonth).show()
                                }){Text(label)}
                            }
                            Tool(Icons.Default.Clear,t.cancel){start="";end="";dates=false}
                        }
                    }
                    Mark(t("Proyectos","Projects","项目"),projects.size)
                    LazyRow(horizontalArrangement=Arrangement.spacedBy(10.dp)) {
                        items(listOf(Doc(id="",kind="project",title=t.all))+projects,key={it.id}) { p->
                            var menu by remember { mutableStateOf(false) }
                            val fg=if(p.id==filter) paper else ink
                            Box {
                                Column(Modifier.width(162.dp).border(1.dp,ink.copy(.35f)).background(if(p.id==filter) ink else paper)
                                    .combinedClickable(onClick={filter=p.id},onDoubleClick={if(p.id!="")open(p.id)},onLongClick={menu=p.id!=""}).padding(14.dp)) {
                                    Text("///",color=if(filter==p.id)fg else red,fontWeight=FontWeight.Black)
                                    Text(p.title,color=fg,fontSize=19.sp,fontWeight=FontWeight.Bold,maxLines=1,overflow=TextOverflow.Ellipsis)
                                    Text(lib.docs.count {it.kind!="project" && (p.id=="" || it.parent==p.id)}.toString().padStart(2,'0'),color=fg,fontFamily=mono)
                                }
                                DropdownMenu(menu,{menu=false}) {
                                    DropdownMenuItem({Text(t("Abrir bloques","Open blocks","打开内容"))},{menu=false;open(p.id)})
                                    DropdownMenuItem({Text(t.delete)},{menu=false;deleting=p})
                                }
                            }
                        }
                    }
                    if(filter!="") TextButton(onClick={open(filter)}){Text(t("Abrir bloques ↗","Open blocks ↗","打开内容 ↗"))}
                }
                val sections=if(project==null) listOf("recent" to t("Recientes","Recent","最近")) else listOf(
                    "note" to t("Notas","Notes","笔记"),"text" to t("Bloques de texto","Text blocks","文本块"),
                    "board" to t("Lienzos","Canvases","画布"),"file" to t.file)
                for((kind,label) in sections) {
                    val rows=docs.flatMap { doc ->
                        when {
                            kind=="recent" || kind==doc.kind -> listOf(doc to null)
                            doc.kind=="note" -> doc.items.filter {it.kind==kind}.map {doc to it}
                            else -> emptyList()
                        }
                    }
                    item { Mark(label,rows.size); if(rows.isEmpty()) Text(t.empty,color=ink.copy(.55f)) }
                    items(rows.chunked(columns)) { row ->
                        Row(horizontalArrangement=Arrangement.spacedBy(16.dp)){
                            for((doc,block) in row) {
                                val id=block?.id?:doc.id
                                Row(Modifier.weight(1f).combinedClickable(onClick={if(selecting)pick(id) else open(doc.id)},
                                    onLongClick={if(project==null)moving=doc else {selecting=true;pick(id)}}).padding(vertical=13.dp),
                                    verticalAlignment=Alignment.CenterVertically) {
                                    if(selecting) Checkbox(id in chosen,{pick(id)})
                                    else Box(Modifier.size(56.dp).border(1.dp,ink.copy(.2f)),contentAlignment=Alignment.Center){
                                        val preview=block?:doc.items.firstOrNull {it.mime.startsWith("image/")}
                                        if(preview?.kind=="file") Thumb(s,preview)
                                        else Icon(if(doc.kind=="board") Icons.Default.CropFree else Icons.Default.Notes,null,tint=red)
                                    }
                                    Column(Modifier.weight(1f).padding(horizontal=12.dp)) {
                                        Text((block?.text?:doc.title).ifBlank {t.empty},fontSize=18.sp,fontWeight=FontWeight.SemiBold,maxLines=2,overflow=TextOverflow.Ellipsis)
                                        Text(if(block!=null) doc.title else (if(doc.kind=="board") t("LIENZO","CANVAS","画布") else t("NOTA","NOTE","笔记"))+" · "+day(doc.modified),
                                            color=red,fontFamily=mono,fontSize=12.sp,maxLines=1)
                                    }
                                    if(!selecting) Icon(Icons.Default.NorthEast,null)
                                }
                            }
                            if(row.size<columns) Spacer(Modifier.weight(1f))
                        }
                        HorizontalDivider()
                    }
                }
                item {Spacer(Modifier.height(48.dp))}
            }
        }
    }
}
