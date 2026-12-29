package mx.personal.mosaico

import android.app.Application
import android.net.Uri
import android.provider.OpenableColumns
import android.util.AtomicFile
import androidx.compose.runtime.*
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.*
import kotlinx.coroutines.channels.Channel
import kotlinx.serialization.json.Json
import kotlinx.serialization.encodeToString
import java.io.File
import java.security.MessageDigest

class Store(app:Application):AndroidViewModel(app) {
    private val db=AtomicFile(File(app.filesDir,"library-v1.json"))
    val assets=File(app.filesDir,"assets")
    var data by mutableStateOf<Library?>(null)
        private set
    var error by mutableStateOf<String?>(null)
    private val writes=Channel<Library>(Channel.CONFLATED)
    private val undo=mutableMapOf<String,ArrayDeque<Doc>>()
    private val redo=mutableMapOf<String,ArrayDeque<Doc>>()
    private var last=""
    private var time=0L
    init {
        viewModelScope.launch(Dispatchers.IO) {
            try {
                assets.mkdirs()
                val library=if(db.baseFile.exists() || File(db.baseFile.path+".bak").exists()) Json.decodeFromString<Library>(db.readFully().decodeToString()) else Library()
                require(library.version==1)
                withContext(Dispatchers.Main) { data=library }
                for(snapshot in writes) {
                    try {
                        val bytes=Json.encodeToString(snapshot).toByteArray()
                        val out=db.startWrite()
                        try { out.write(bytes); db.finishWrite(out) }
                        catch(e:Exception) { db.failWrite(out); throw e }
                    } catch(e:Exception) { report(e) }
                }
            } catch(e:Exception) { report(e) }
        }
    }
    fun report(e:Exception) { viewModelScope.launch { error=e.localizedMessage ?: e.toString() } }
    fun save(next:Library) { data=next; writes.trySend(next) }
    fun doc(id:String)=data?.docs?.find { it.id==id }
    private fun put(d:Doc) {
        val lib=data?:return
        save(lib.copy(docs=lib.docs.filterNot { it.id==d.id }+d.copy(modified=System.currentTimeMillis())))
    }
    fun add(d:Doc):String { put(d); return d.id }
    fun remove(ids:Set<String>, content:Boolean=true) {
        undo.clear(); redo.clear(); last=""
        save(data!!.remove(ids,content))
    }
    private fun push(stack:MutableMap<String,ArrayDeque<Doc>>,d:Doc) {
        val q=stack.getOrPut(d.id){ArrayDeque()}
        if(q.size>=60) q.removeFirst()
        q.addLast(d)
    }
    fun edit(id:String, typing:String="", change:(Doc)->Doc) {
        val old=doc(id)?:return
        val next=change(old)
        if(old==next) return
        val now=System.currentTimeMillis()
        if(typing.isEmpty() || last!=id+typing || now-time>900) push(undo,old)
        last=id+typing; time=now
        redo.remove(id); put(next)
    }
    fun history(id:String, forward:Boolean) {
        val stack=if(forward) redo else undo
        val old=stack[id]?.removeLastOrNull()?:return
        push(if(forward) undo else redo,doc(id)?:return)
        last=""; put(old)
    }
    fun load(uri:Uri, done:(Item)->Unit): Job {
        return viewModelScope.launch {
            try {
                val item=withContext(Dispatchers.IO) {
                    val resolver=getApplication<Application>().contentResolver
                    val mime=resolver.getType(uri)?:"application/octet-stream"
                    val name=resolver.query(uri,arrayOf(OpenableColumns.DISPLAY_NAME),null,null,null)?.use {
                        if(it.moveToFirst()) it.getString(0) else null
                    } ?: mime
                    val temp=File.createTempFile("tmp",null,assets)
                    try {
                        val digest=MessageDigest.getInstance("SHA-256")
                        requireNotNull(resolver.openInputStream(uri)).use { input ->
                            java.security.DigestInputStream(input,digest).use { stream ->
                                temp.outputStream().use { stream.copyTo(it) }
                            }
                        }
                        val hash=digest.digest().joinToString("") { "%02x".format(it) }
                        val file=File(assets,hash)
                        check(file.exists() || temp.renameTo(file))
                        val ratio=aspect(file,mime)
                        Item(kind="file",text=name,asset=hash,mime=mime,w=220f*minOf(1f,ratio),h=220f/maxOf(1f,ratio))
                    } finally { temp.delete() }
                }
                done(item)
            } catch(e:Exception) { report(e) }
        }
    }
}
