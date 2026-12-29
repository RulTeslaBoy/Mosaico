package mx.personal.mosaico

import java.io.InputStream

// Read the GIF block structure. Image payloads may themselves contain separator bytes.
fun durations(input:InputStream):List<Int> {
    fun byte()=input.read().also {require(it>=0)}
    fun skip(n:Int){repeat(n){byte()}}
    fun blocks(){while(true){val size=byte(); if(size==0)return;skip(size)}}
    fun palette(flags:Int){if(flags and 128!=0)skip(6 shl (flags and 7))}
    require((1..6).map {byte().toChar()}.joinToString("") in listOf("GIF87a","GIF89a"))
    skip(4)
    val flags=byte()
    skip(2);palette(flags)
    val result=mutableListOf<Int>()
    var ms=100
    while(true) when(byte()){
        0x3b->return result
        0x21->if(byte()==0xf9){
            require(byte()==4);byte()
            ms=((byte()+byte()*256)*10).let {if(it==0)100 else it}
            skip(2)
        } else blocks()
        0x2c->{skip(8);palette(byte());byte();blocks();result+=ms;ms=100}
        else->error("GIF")
    }
}
