package mx.personal.mosaico

import android.text.*
import android.text.style.*
import android.widget.EditText
import android.graphics.Typeface
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.*
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.*
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.widget.doAfterTextChanged
import kotlinx.coroutines.launch

private fun spans(e:Editable)=e.getSpans(0,e.length,CharacterStyle::class.java).mapNotNull {
    val code=when(it){
        is StyleSpan->it.style
        is UnderlineSpan->4
        is StrikethroughSpan->5
        is AbsoluteSizeSpan->100+it.size
        else->return@mapNotNull null
    }
    Style(e.getSpanStart(it),e.getSpanEnd(it),code)
}
private fun span(code:Int):CharacterStyle=when(code){
    4->UnderlineSpan()
    5->StrikethroughSpan()
    in 101..172->AbsoluteSizeSpan(code-100,true)
    else->StyleSpan(code)
}
private fun EditText.toggle(code:Int) {
    val a=selectionStart.coerceAtLeast(0)
    val b=selectionEnd.coerceAtLeast(0)
    val start=if(a==b) 0 else minOf(a,b)
    val end=if(a==b) length() else maxOf(a,b)
    if(start==end) return
    val old=text.getSpans(start,end,CharacterStyle::class.java).filter {
        when(it){
            is UnderlineSpan->code==4
            is StrikethroughSpan->code==5
            is StyleSpan->it.style==code
            is AbsoluteSizeSpan->code>100
            else->false
        }
    }
    val remove=old.any {text.getSpanStart(it)<=start && text.getSpanEnd(it)>=end}
    for(mark in old){
        val l=text.getSpanStart(mark)
        val r=text.getSpanEnd(mark)
        text.removeSpan(mark)
        val n=if(mark is AbsoluteSizeSpan) mark.size+100 else code
        if(l<start) text.setSpan(span(n),l,start,Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
        if(r>end) text.setSpan(span(n),end,r,Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
    }
    if(!remove || code>100) text.setSpan(span(code),start,end,Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
}
private fun EditText.check() {
    val start=text.take(selectionStart.coerceAtLeast(0)).lastIndexOf('\n')+1
    when(text.drop(start).take(2).toString()) {
        "☐ "->text.replace(start,start+2,"☑ ")
        "☑ "->text.delete(start,start+2)
        else->text.insert(start,"☐ ")
    }
}
@Composable fun History(s:Store,id:String) {
    val t=Language.current
    Tool(Icons.Default.Undo,t("Deshacer","Undo","撤销")){s.history(id,false)}
    Tool(Icons.Default.Redo,t("Rehacer","Redo","重做")){s.history(id,true)}
}
@Composable fun Title(s:Store,d:Doc) {
    val t=Language.current
    androidx.compose.foundation.text.BasicTextField(d.title,{v->s.edit(d.id,"title"){it.copy(title=v)}},
        Modifier.fillMaxWidth().padding(vertical=10.dp),textStyle=MaterialTheme.typography.headlineMedium.copy(color=ink,fontWeight=androidx.compose.ui.text.font.FontWeight.Bold),
        cursorBrush=androidx.compose.ui.graphics.SolidColor(red),decorationBox={content->
            if(d.title.isEmpty()) Text(if(d.kind=="note")t.note else t.board)
            content()
        })
}
@Composable private fun Rich(s:Store,d:Doc,b:Item,focus:(EditText)->Unit) {
    val color=ink.toArgb()
    val t=Language.current
    val focused by rememberUpdatedState(focus)
    var updating by remember {mutableStateOf(false)}
    AndroidView(factory={ctx->
        EditText(ctx).apply {
            background=null
            minLines=1
            setPadding(0,0,0,0)
            gravity=android.view.Gravity.TOP
            setHorizontallyScrolling(false)
            setOnFocusChangeListener { _,yes->if(yes) focused(this) }
            doAfterTextChanged { value->
                if(!updating && value!=null) {
                    val prev=s.doc(d.id)?.items?.find { it.id==b.id }?:return@doAfterTextChanged
                    val raw=value.toString()
                    val cursor=selectionStart
                    val next=nextCheck(prev.text,raw,cursor)
                    if(next!=raw) {
                        updating=true
                        if(next.length>raw.length) value.insert(cursor,"☐ ") else value.delete(cursor-3,cursor)
                        updating=false
                    }
                    val marks=spans(value)
                    s.edit(d.id,b.id){doc->doc.copy(items=doc.items.map {if(it.id==b.id)it.copy(text=value.toString(),styles=marks) else it})}
                }
            }
        }
    },modifier=Modifier.fillMaxWidth().heightIn(min=48.dp).padding(10.dp),update={view->
        view.setTextColor(color)
        view.hint=t.text
        view.setHintTextColor(androidx.core.graphics.ColorUtils.setAlphaComponent(color,110))
        view.textSize=b.size.toFloat()
        if(view.text.toString()!=b.text || spans(view.text)!=b.styles) {
            if(android.view.inputmethod.BaseInputConnection.getComposingSpanStart(view.text)<0) {
                updating=true
                val pos=view.selectionStart
                val styled=SpannableStringBuilder(b.text)
                b.styles.filter {it.start>=0 && it.end<=b.text.length && it.start<it.end}.forEach {
                    styled.setSpan(span(it.code),it.start,it.end,Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                }
                view.setText(styled)
                view.setSelection(pos.coerceIn(0,b.text.length))
                updating=false
            }
        }
    })
}
@Composable fun Editor(s:Store,d:Doc,back:()->Unit,open:(String)->Unit) {
    val t=Language.current
    var organize by rememberSaveable {mutableStateOf(false)}
    var linking by remember {mutableStateOf(false)}
    var media by remember {mutableStateOf<Item?>(null)}
    var deleting by remember {mutableStateOf<Item?>(null)}
    var current by remember {mutableStateOf<Pair<String,EditText>?>(null)}
    var sizeMenu by remember {mutableStateOf(false)}
    val state=rememberLazyListState()
    val scope=rememberCoroutineScope()
    fun append(b:Item){
        s.edit(d.id){it.copy(items=it.items+b)}
        scope.launch {state.animateScrollToItem(d.items.size+1)}
    }
    val picker=rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()){uris->uris.forEach {s.load(it,::append)}}
    if(linking) AlertDialog(onDismissRequest={linking=false},title={Text(t.board)},text={
        Column(Modifier.verticalScroll(rememberScrollState())) {
            fun link(id:String){append(Item(kind="board",link=id));linking=false}
            TextButton(onClick={link(s.add(Doc(kind="board",title=t.board,parent=d.parent)))}){Text("+ "+t.board)}
            s.data!!.docs.filter { it.kind=="board" }.forEach {board->
                TextButton(onClick={link(board.id)}){Text(board.title)}
            }
        }
    },confirmButton={TextButton(onClick={linking=false}){Text(t.cancel)}})
    media?.let { Viewer(s,it){media=null} }
    deleting?.let {b-> Prompt(t("¿Eliminar bloque?","Delete block?","删除内容块？"),close={deleting=null}){
        s.edit(d.id){it.copy(items=it.items-b)}
    }}
    Box(Modifier.fillMaxSize(),contentAlignment=Alignment.TopCenter) {
        Column(Modifier.widthIn(max=850.dp).fillMaxSize().padding(horizontal=14.dp)) {
            Row(verticalAlignment=Alignment.CenterVertically) {
                Tool(Icons.Default.ArrowBack,t.back){back()}
                Spacer(Modifier.weight(1f))
                History(s,d.id)
                TextButton(onClick={organize=!organize;current?.second?.clearFocus();current=null}){
                    Text(if(organize)t.done else t("Organizar","Arrange","整理"))
                }
            }
            LazyColumn(Modifier.weight(1f),state,verticalArrangement=Arrangement.spacedBy(10.dp)){
                item {Mark(t("Bloques","Blocks","内容块"),d.items.size); Title(s,d)}
                itemsIndexed(d.items,key={_,b->b.id}) {index,b->
                    Column(Modifier.animateItem().fillMaxWidth().border(1.dp,ink.copy(.32f),RoundedCornerShape(8.dp)).clip(RoundedCornerShape(8.dp))) {
                        if(organize) Row(verticalAlignment=Alignment.CenterVertically){
                            fun move(i:Int){s.edit(d.id){it.copy(items=it.items.move(b.id,i))}}
                            Icon(Icons.Default.DragHandle,t("Arrastrar","Drag","拖动"),Modifier.size(48.dp).pointerInput(b.id){
                                var delta=0f
                                detectDragGestures(onDragStart={delta=0f},onDragEnd={
                                    val rows=state.layoutInfo.visibleItemsInfo
                                    val y=rows.find {it.key==b.id}?.let {it.offset+it.size/2+delta}
                                    if(y!=null) rows.filter {it.index>0}.minByOrNull { kotlin.math.abs(it.offset+it.size/2-y) }?.let {move(it.index-1)}
                                }){change,amount->change.consume();delta+=amount.y}
                            },tint=red)
                            Spacer(Modifier.weight(1f))
                            Tool(Icons.Default.ArrowUpward,t("Subir","Up","上移")){move(index-1)}
                            Tool(Icons.Default.ArrowDownward,t("Bajar","Down","下移")){move(index+1)}
                            Tool(Icons.Default.Delete,t.delete){deleting=b}
                        }
                        when(b.kind) {
                            "text"->Rich(s,d,b){current=b.id to it}
                            "file"->Column(Modifier.fillMaxWidth().clickable{media=b}){
                                Box(Modifier.fillMaxWidth().height(190.dp)){Thumb(s,b)}
                                Text(b.text,Modifier.padding(10.dp))
                            }
                            "board"->s.doc(b.link)?.let {board->
                                Column(Modifier.fillMaxWidth().clickable{open(board.id)}) {
                                    PreviewBoard(s,board)
                                    Text("↗  "+board.title,Modifier.padding(12.dp),color=red)
                                }
                            }?:Text(t.empty)
                        }
                    }
                }
                item {Spacer(Modifier.height(50.dp))}
            }
            HorizontalDivider()
            val pair=current
            if(pair!=null && !organize && d.items.any { it.id==pair.first }) {
                val edit=pair.second
                fun style(n:Int) {
                    edit.toggle(n)
                    s.edit(d.id){doc->doc.copy(items=doc.items.map {if(it.id==pair.first)it.copy(styles=spans(edit.text)) else it})}
                }
                Row(verticalAlignment=Alignment.CenterVertically){
                    Row(Modifier.weight(1f).horizontalScroll(rememberScrollState()),verticalAlignment=Alignment.CenterVertically) {
                        Tool(Icons.Default.Checklist,t("Lista","Checklist","清单")){edit.check()}
                        Tool(Icons.Default.FormatBold,t("Negrita","Bold","粗体")){style(Typeface.BOLD)}
                        Tool(Icons.Default.FormatItalic,t("Cursiva","Italic","斜体")){style(Typeface.ITALIC)}
                        Box {
                            TextButton(onClick={sizeMenu=true}){Text("Aa")}
                            DropdownMenu(sizeMenu,{sizeMenu=false}) {
                                var points by remember {mutableIntStateOf(d.items.first { it.id==pair.first }.size)}
                                Text("$points pt",Modifier.padding(horizontal=16.dp))
                                Slider(points.toFloat(),{points=it.toInt()},Modifier.width(236.dp).padding(horizontal=16.dp),valueRange=1f..72f)
                                TextButton(onClick={
                                    if(edit.selectionStart!=edit.selectionEnd) style(100+points)
                                    else s.edit(d.id){doc->doc.copy(items=doc.items.map {if(it.id==pair.first) it.copy(size=points,styles=it.styles.filter {mark->mark.code<100}) else it})}
                                    sizeMenu=false
                                }){Text(t.done)}
                            }
                        }
                        Tool(Icons.Default.FormatUnderlined,t("Subrayado","Underline","下划线")){style(4)}
                        Tool(Icons.Default.StrikethroughS,t("Tachado","Strike","删除线")){style(5)}
                    }
                    val keyboard=androidx.compose.ui.platform.LocalSoftwareKeyboardController.current
                    Tool(Icons.Default.Check,t.done){edit.clearFocus();keyboard?.hide();current=null}
                }
            } else Row(Modifier.fillMaxWidth(),horizontalArrangement=Arrangement.SpaceEvenly) {
                Tool(Icons.Default.TextFields,t.text){append(Item())}
                Tool(Icons.Default.AttachFile,t.file){picker.launch(arrayOf("*/*"))}
                Tool(Icons.Default.CropFree,t.board){linking=true}
            }
        }
    }
}
