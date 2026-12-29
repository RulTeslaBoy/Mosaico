package mx.personal.mosaico

import java.io.File
import android.graphics.BitmapFactory

fun aspect(file:File,mime:String):Float {
    if(!mime.startsWith("image/")) return 1.6f
    val o=BitmapFactory.Options().apply { inJustDecodeBounds=true }
    BitmapFactory.decodeFile(file.path,o)
    return if(o.outWidth>0 && o.outHeight>0) o.outWidth.toFloat()/o.outHeight else 1f
}
