package mx.personal.mosaico

import android.content.Context
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.platform.LocalContext
import java.io.File
import java.security.MessageDigest
import java.util.zip.*
import kotlinx.coroutines.*
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

private val digestName=Regex("[0-9a-f]{64}")

// Re-key the entire graph, including groups and links, before importing a copy.
fun Library.restoreCopies():List<Doc> {
    require(version==1)
    val documents=docs.associate {it.id to uid()}
    require(documents.size==docs.size && "" !in documents)
    val objects=docs.flatMap {it.items}
    val ids=objects.associate {it.id to uid()}
    require(ids.size==objects.size && "" !in ids)
    val groups=mutableMapOf<String,String>()
    return docs.map {d->
        require(d.kind in listOf("project","note","board") && d.zoom in .005f..10f)
        require(kotlin.math.abs(d.cx)<1e8 && kotlin.math.abs(d.cy)<1e8)
        d.copy(id=documents.getValue(d.id),parent=documents[d.parent].orEmpty(),items=d.items.map {b->
            require(b.kind in listOf("text","board","file"))
            require(b.asset.isEmpty() || digestName.matches(b.asset))
            require(b.kind!="file" || b.asset.isNotEmpty())
            require(b.size in 1..72 && b.w>0f && b.w<=2500f && b.h>0f && b.h<=2500f)
            require(kotlin.math.abs(b.x)<1e8 && kotlin.math.abs(b.y)<1e8)
            require(b.styles.all {it.start>=0 && it.start<it.end && it.end<=b.text.length && (it.code in 1..5 || it.code in 101..172)})
            b.copy(id=ids.getValue(b.id),link=documents[b.link].orEmpty(),
                group=if(b.group.isEmpty()) "" else groups.getOrPut(b.group){uid()},
                links=b.links.mapNotNull {ids[it]}.toSet())
        })
    }
}
private fun archive(ctx:Context,uri:Uri,lib:Library,assets:File) {
    ZipOutputStream(requireNotNull(ctx.contentResolver.openOutputStream(uri)).buffered()).use {out->
        out.putNextEntry(ZipEntry("library.json"))
        out.write(Json.encodeToString(Library(docs=lib.docs)).toByteArray())
        out.closeEntry()
        lib.docs.flatMap {it.items}.map {it.asset}.filter {it.isNotEmpty()}.distinct().forEach {hash->
            require(digestName.matches(hash))
            out.putNextEntry(ZipEntry(hash))
            File(assets,hash).inputStream().use {it.copyTo(out)}
            out.closeEntry()
        }
    }
}
private fun restore(ctx:Context,uri:Uri,assets:File):List<Doc> {
    ZipInputStream(requireNotNull(ctx.contentResolver.openInputStream(uri)).buffered()).use {input->
        require(input.nextEntry?.name=="library.json")
        val header=java.io.ByteArrayOutputStream()
        val buffer=ByteArray(65536)
        while(true) {
            val n=input.read(buffer)
            if(n<0) break
            require(header.size()+n<=32*1024*1024)
            header.write(buffer,0,n)
        }
        val copies=Json.decodeFromString<Library>(header.toString("UTF-8")).restoreCopies()
        val needed=copies.flatMap {it.items}.map {it.asset}.filter {it!=""}.toMutableSet()
        val stage=File(ctx.cacheDir,uid())
        check(stage.mkdir())
        try {
            val available=stage.usableSpace/2
            var total=0L
            while(true) {
                val entry=input.nextEntry?:break
                val hash=entry.name
                require(needed.remove(hash))
                val digest=MessageDigest.getInstance("SHA-256")
                File(stage,hash).outputStream().use {out->
                    while(true){
                        val n=input.read(buffer)
                        if(n<0) break
                        total+=n
                        require(total<=available)
                        digest.update(buffer,0,n)
                        out.write(buffer,0,n)
                    }
                }
                check(digest.digest().joinToString(""){"%02x".format(it)}==hash)
            }
            require(needed.isEmpty())
            stage.listFiles()!!.forEach {f->
                val to=File(assets,f.name)
                check(to.isFile || f.renameTo(to))
            }
            return copies
        } finally {stage.deleteRecursively()}
    }
}
@Composable fun Transfer(s:Store) {
    val ctx=LocalContext.current
    val t=Language.current
    val scope=rememberCoroutineScope()
    var busy by remember {mutableStateOf(false)}
    var success by remember {mutableStateOf(false)}
    fun transfer(uri:Uri?,save:Boolean) {
        if(uri==null)return
        busy=true;success=false
        scope.launch {
            try {
                val lib=s.data!!
                if(save) withContext(Dispatchers.IO){archive(ctx,uri,lib,s.assets)}
                else {
                    val copies=withContext(Dispatchers.IO){restore(ctx,uri,s.assets)}
                    val current=s.data!!
                    s.save(current.copy(docs=current.docs+copies))
                }
                success=true
            }catch(e:Exception){if(e !is CancellationException)s.report(e)}
            finally {busy=false}
        }
    }
    val save=rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/zip")){transfer(it,true)}
    val read=rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()){transfer(it,false)}
    Column {
        Mark(t("Biblioteca","Library","资料库"),s.data!!.docs.size)
        Text(t("El ZIP contiene notas y archivos sin cifrar. Guárdalo en una carpeta privada.","The ZIP includes unencrypted notes and files. Keep it private.","压缩包包含未加密的笔记和文件，请妥善保管。"))
        TextButton(onClick={save.launch("Mosaico-Android.zip")},enabled=!busy){Text(t("Exportar biblioteca","Export library","导出资料库"))}
        TextButton(onClick={read.launch(arrayOf("application/zip","application/octet-stream"))},enabled=!busy){Text(t("Importar como copia","Import as copy","导入副本"))}
        if(busy) LinearProgressIndicator()
        if(success) Text(t.done)
    }
}
