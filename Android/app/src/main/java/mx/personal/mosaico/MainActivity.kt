package mx.personal.mosaico

import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.activity.enableEdgeToEdge
import android.os.Bundle

class MainActivity:ComponentActivity() {
    private val store by viewModels<Store>()
    override fun onCreate(savedInstanceState:Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { App(store) }
    }
}
