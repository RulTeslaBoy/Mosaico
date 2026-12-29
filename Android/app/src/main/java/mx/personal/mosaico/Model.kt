package mx.personal.mosaico

import kotlinx.serialization.Serializable
import java.util.UUID
import kotlin.math.*

fun uid() = UUID.randomUUID().toString()

@Serializable data class Style(val start:Int,val end:Int,val code:Int)
@Serializable data class Item(
    val id:String = uid(), val kind:String = "text", val text:String = "",
    val link:String = "", val asset:String = "", val mime:String = "",
    val size:Int = 17, val bold:Boolean = false, val italic:Boolean = false,
    val x:Float = 0f, val y:Float = 0f, val w:Float = 210f, val h:Float = 120f,
    val angle:Float = 0f, val locked:Boolean = false, val group:String = "",
    val styles:List<Style> = emptyList(), val links:Set<String> = emptySet()
) {
    fun hit(px:Float, py:Float):Boolean {
        val r = Math.toRadians(angle.toDouble())
        val dx = px-x
        val dy = py-y
        return abs(dx*cos(r)+dy*sin(r)) <= w/2 && abs(dy*cos(r)-dx*sin(r)) <= h/2
    }
    fun extent(horizontal:Boolean):Float {
        val r = Math.toRadians(angle.toDouble())
        return ((abs(cos(r)) * (if(horizontal) w else h) + abs(sin(r)) * (if(horizontal) h else w))/2).toFloat()
    }
}
@Serializable data class Doc(
    val id:String = uid(), val kind:String, val title:String, val parent:String = "",
    val items:List<Item> = emptyList(), val modified:Long = System.currentTimeMillis(),
    val cx:Float = 0f, val cy:Float = 0f, val zoom:Float = 1f
)
@Serializable data class Library(val version:Int = 1, val docs:List<Doc> = emptyList(),
    val lang:Int = 0, val theme:Int = 0) {
    fun remove(ids:Set<String>, content:Boolean):Library {
        val candidates = docs.filter { it.id in ids || (content && it.parent in ids) }
        val shared = docs.minus(candidates.toSet()).flatMap { it.items }.filterNot { it.id in ids }.map { it.link }.toSet()
        val removed = candidates.filterNot { it.kind=="board" && it.id in shared }.map { it.id }.toSet()
        return copy(docs=docs.filterNot { it.id in removed }.map { d ->
            val next = d.items.filterNot { it.id in ids }
            d.copy(parent=if(d.parent in removed) "" else d.parent, items=next)
        })
    }
}
fun List<Item>.move(id:String, to:Int):List<Item> {
    val from=indexOfFirst { it.id==id }
    if(from<0 || to !in indices) return this
    return toMutableList().apply { add(to,removeAt(from)) }
}
fun nextCheck(before:String, after:String, cursor:Int):String {
    if(after.length!=before.length+1 || cursor !in 1..after.length || after[cursor-1]!='\n') return after
    val row=after.take(cursor-1).substringAfterLast('\n')
    if(!(row.startsWith("☐ ") || row.startsWith("☑ "))) return after
    return if(row.length==2) after.dropLast(after.length-cursor+3)+after.drop(cursor)
        else after.take(cursor)+"☐ "+after.drop(cursor)
}
fun alignment(moving:List<Item>, fixed:List<Item>, horizontal:Boolean, tolerance:Float):Pair<Float,Float>? {
    fun edges(i:Item):List<Float> {
        val c=if(horizontal) i.x else i.y
        val half=i.extent(horizontal)
        return listOf(c-half,c,c+half)
    }
    val targets=fixed.flatMap(::edges)
    return moving.flatMap(::edges).asSequence().flatMap { a -> targets.asSequence().map { b -> b-a to b } }
        .filter { abs(it.first)<tolerance }.minByOrNull { abs(it.first) }
}
