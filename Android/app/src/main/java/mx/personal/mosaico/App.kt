package mx.personal.mosaico
@androidx.compose.runtime.Composable fun App(store:Store) {
    androidx.compose.material3.Text(store.data?.docs?.size?.toString()?:"Mosaico")
}
