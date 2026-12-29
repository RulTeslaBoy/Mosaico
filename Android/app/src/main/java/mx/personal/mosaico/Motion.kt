package mx.personal.mosaico

import androidx.compose.animation.*
import androidx.compose.animation.core.*
import androidx.compose.foundation.*
import androidx.compose.foundation.layout.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.*
import androidx.compose.ui.graphics.*
import androidx.compose.ui.graphics.drawscope.*
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.flow.first

// Two mirrored tesserae per ray, with the same proportions as LaunchStar.svg.
@Composable fun LaunchStar(ready:Boolean) {
    var finished by rememberSaveable { mutableStateOf(false) }
    if(finished) return
    val phase=remember { Animatable(0f) }
    val opacity=remember { Animatable(1f) }
    val loaded by rememberUpdatedState(ready)
    LaunchedEffect(Unit) {
        phase.animateTo(1f,tween(620,easing=LinearEasing))
        snapshotFlow {loaded}.first {it}
        opacity.animateTo(0f,tween(180))
        finished=true
    }
    Box(Modifier.fillMaxSize().graphicsLayer {alpha=opacity.value}.background(paper)
        .pointerInput(Unit){awaitPointerEventScope {while(true) awaitPointerEvent().changes.forEach {it.consume()}}},
        contentAlignment=Alignment.Center) {
        Canvas(Modifier.size(132.dp)) {
            val unit=size.width/1024f
            for(i in 0..7) {
                val progress=FastOutSlowInEasing.transform(((phase.value-i*.057f)/.56f).coerceIn(0f,1f))
                if(progress==0f) continue
                val length=if(i%2==0)436f else 349f
                rotate(i*45f-12f*(1-progress)) {
                    for(sign in listOf(-1f,1f)) {
                        val slide=100f*(1-progress)
                        val path=Path().apply {
                            moveTo(center.x+sign*6*unit,center.y-(30+slide)*unit)
                            lineTo(center.x+sign*6*unit,center.y-(length+slide)*unit)
                            lineTo(center.x+sign*77*unit,center.y-(201+slide)*unit)
                            close()
                        }
                        drawPath(path,if(sign<0)Color(0xFFED172A) else Color(0xFFCE0E1B),alpha=progress)
                    }
                }
            }
        }
    }
}

@Composable fun PageTransition(stack:List<String>,content:@Composable (String)->Unit) {
    AnimatedContent(targetState=stack,modifier=Modifier.fillMaxSize(),contentKey={it.last()},
        transitionSpec={
            val entering=targetState.size>initialState.size
            val direction=if(entering)1 else -1
            val appear=fadeIn(tween(190)) + slideInHorizontally(tween(260)){direction*it/8} +
                scaleIn(tween(240),initialScale=if(entering).975f else .99f)
            val disappear=fadeOut(tween(125)) + slideOutHorizontally(tween(180)){-direction*it/12}
            appear togetherWith disappear
        },label="Mosaico route") {path->
        Box(Modifier.fillMaxSize().background(paper)){content(path.last())}
    }
}
