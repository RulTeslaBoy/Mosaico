package mx.personal.mosaico

import androidx.compose.animation.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.UnfoldMore
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.*
import androidx.compose.ui.*
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.*
import java.time.*
import java.text.Normalizer

data class Filters(val type:Int=0,val any:Boolean=false,val titles:Boolean=false,val from:String="",val end:String="") {
    val invalid get()=from!="" && end!="" && from>end
    fun week(today:LocalDate)=copy(from=today.minusDays(6).toString(),end=today.toString())
    fun matches(d:Doc,words:List<String>,date:String):Boolean {
        if(type==1 && d.kind!="note" || type==2 && d.kind!="board")return false
        if(date<from || end!="" && date>end)return false
        if(words.isEmpty())return true
        val title=normalized(d.title)
        val body by lazy {if(titles) "" else normalized(d.items.joinToString(" "){it.text})}
        fun match(word:String)=word in title || word in body
        return if(any)words.any(::match) else words.all(::match)
    }
    companion object {
        private val accents=Regex("\\p{M}+")
        private fun normalized(s:String)=Normalizer.normalize(s.lowercase(),Normalizer.Form.NFD).replace(accents,"")
        fun words(s:String)=normalized(s).split(Regex("\\s+")).filter(String::isNotBlank)
        val saver=listSaver<Filters,Any>({listOf(it.type,it.any,it.titles,it.from,it.end)},
            {Filters(it[0] as Int,it[1] as Boolean,it[2] as Boolean,it[3] as String,it[4] as String)})
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable fun SearchOptions(initial:Filters,cancel:()->Unit,apply:(Filters)->Unit) {
    var f by rememberSaveable(stateSaver=Filters.saver){mutableStateOf(initial)}
    val t=Language.current
    val muted=ink.copy(.55f)
    val background=if(paper==Color.White) Color(0xFFF2F2F7) else Color(0xFF080808)
    val card=if(paper==Color.White) Color.White else Color(0xFF212124)
    val context=LocalContext.current
    @Composable fun Group(label:String,content:@Composable ColumnScope.()->Unit) {
        if(label.isNotEmpty()) Text(label,Modifier.padding(start=18.dp,bottom=10.dp),fontWeight=FontWeight.SemiBold,color=muted)
        Column(Modifier.fillMaxWidth().background(card,RoundedCornerShape(26.dp)).padding(horizontal=19.dp),content=content)
        Spacer(Modifier.height(24.dp))
    }
    @Composable fun Line(label:String,right:@Composable ()->Unit){
        Row(Modifier.fillMaxWidth().heightIn(min=54.dp),verticalAlignment=Alignment.CenterVertically){
            Text(label,Modifier.weight(1f),fontSize=17.sp)
            right()
        }
    }
    @Composable fun DateLine(title:String,value:String,set:(String)->Unit) {
        fun choose(){
            val now=if(value=="")LocalDate.now() else LocalDate.parse(value)
            android.app.DatePickerDialog(context,{_,y,m,d->set(LocalDate.of(y,m+1,d).toString())},now.year,now.monthValue-1,now.dayOfMonth).show()
        }
        HorizontalDivider(color=ink.copy(.1f))
        Line(title){
            if(value!="")TextButton(onClick={choose()}){Text(value)}
            Switch(value!="",{if(it) choose() else set("")})
        }
    }
    ModalBottomSheet(onDismissRequest=cancel,sheetState=rememberModalBottomSheetState(skipPartiallyExpanded=true),
        containerColor=background,contentColor=ink,dragHandle=null,shape=RoundedCornerShape(topStart=34.dp,topEnd=34.dp)) {
        Column(Modifier.fillMaxHeight(.95f).padding(horizontal=16.dp)) {
            Row(Modifier.fillMaxWidth().padding(vertical=15.dp),verticalAlignment=Alignment.CenterVertically) {
                Text(t("Búsqueda avanzada","Advanced search","高级搜索"),Modifier.weight(1f).padding(start=12.dp),
                    fontSize=18.sp,fontWeight=FontWeight.SemiBold,textAlign=androidx.compose.ui.text.style.TextAlign.Center)
                FilledTonalButton(onClick={apply(f)},enabled=!f.invalid,colors=ButtonDefaults.filledTonalButtonColors(containerColor=card,contentColor=red)){Text(t.done)}
            }
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Group(t("Contenido","Content","内容")){
                    Row(Modifier.fillMaxWidth().padding(vertical=13.dp).background(ink.copy(.07f),CircleShape).padding(3.dp)) {
                        listOf(t("Todo","All","全部"),t("Notas","Notes","笔记"),t("Lienzos","Canvases","画布")).forEachIndexed { i,name->
                            val color by animateColorAsState(if(i==f.type)card else Color.Transparent,label="scope")
                            Box(Modifier.weight(1f).background(color,CircleShape).clickable {f=f.copy(type=i)}.heightIn(min=38.dp),contentAlignment=Alignment.Center){
                                Text(name,fontWeight=FontWeight.Medium,fontSize=14.sp)
                            }
                        }
                    }
                    HorizontalDivider(color=ink.copy(.1f))
                    Line(t("Palabras","Words","关键词")) {
                        var show by remember {mutableStateOf(false)}
                        val values=listOf(t("Todas","All","全部"),t("Cualquiera","Any","任意"))
                        Box {
                            TextButton(onClick={show=true}){Text(values[if(f.any)1 else 0],fontSize=17.sp);Icon(Icons.Default.UnfoldMore,null)}
                            DropdownMenu(show,{show=false}){
                                values.forEachIndexed {i,name->DropdownMenuItem({Text(name)},{f=f.copy(any=i==1);show=false})}
                            }
                        }
                    }
                    HorizontalDivider(color=ink.copy(.1f))
                    Line(t("Solo títulos","Titles only","仅标题")){Switch(f.titles,{f=f.copy(titles=it)})}
                }
                Group(t("Fecha de modificación","Date modified","修改日期")){
                    Text(t("Últimos 7 días","Last 7 days","最近七天"),Modifier.fillMaxWidth().clickable {f=f.week(LocalDate.now())}.padding(vertical=16.dp),color=red,fontSize=17.sp)
                    DateLine(t("Desde","From","从"),f.from){f=f.copy(from=it)}
                    DateLine(t("Hasta","To","至"),f.end){f=f.copy(end=it)}
                    if(f.invalid)Text(t("Revisa el intervalo de fechas.","Check the date range.","请检查日期范围。"),Modifier.padding(bottom=12.dp),color=red)
                }
                Group(""){
                    Text(t("Restablecer filtros","Reset filters","重置筛选条件"),Modifier.fillMaxWidth().clickable {f=Filters()}.padding(vertical=16.dp),color=red,fontSize=17.sp)
                }
            }
        }
    }
}
