package mx.personal.mosaico

import org.junit.Test
import org.junit.Assert.*

class ModelTest {
    @Test fun checks() {
        assertEquals("☑ A\n☐ ", nextCheck("☑ A","☑ A\n",4))
        assertEquals("", nextCheck("☐ ","☐ \n",3))
    }
    @Test fun boundary() {
        val a=Item(w=200f,h=40f,angle=90f)
        assertFalse(a.hit(80f,0f))
        assertTrue(a.hit(0f,80f))
        assertEquals(3f,alignment(listOf(a),listOf(a.copy(x=43f)),true,5f)!!.first,.01f)
    }
    @Test fun order() {
        val a=Item(); val b=Item()
        assertEquals(listOf(b,a),listOf(a,b).move(a.id,1))
        assertEquals(listOf(a),listOf(a).move(a.id,-1))
    }
    @Test fun sharedBoard() {
        val board=Doc(kind="board",title="A",parent="p")
        val lib=Library(docs=listOf(board,Doc(id="p",kind="project",title="P"),
            Doc(kind="note",title="B",items=listOf(Item(link=board.id)))))
        assertEquals("",lib.remove(setOf("p"),true).docs.first { it.id==board.id }.parent)
    }
}

class ArchiveTest {
    @Test fun restoreLinks() {
        val board=Doc(kind="board",title="画布")
        val note=Doc(kind="note",title="Nota",items=listOf(Item(kind="board",link=board.id)))
        val copies=Library(docs=listOf(board,note)).restoreCopies()
        assertNotEquals(board.id,copies.first().id)
        assertEquals(copies.first().id,copies.last().items.single().link)
    }
    @Test(expected=IllegalArgumentException::class) fun rejectTraversal() {
        Library(docs=listOf(Doc(kind="note",title="",items=listOf(Item(kind="file",asset="../x"))))).restoreCopies()
    }
    @Test fun gifTiming(){
        val header="GIF89a".toByteArray()+ByteArray(7)
        fun frame(delay:Int)=byteArrayOf(33,-7,4,0,delay.toByte(),0,0,0,44)+ByteArray(9)+byteArrayOf(2,2,44,59,0)
        assertEquals(listOf(30,120),durations((header+frame(3)+frame(12)+59.toByte()).inputStream()))
    }
}
