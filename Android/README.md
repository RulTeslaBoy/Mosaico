# Mosaico para Android

Versión de desarrollo basada en el comportamiento de Mosaico iOS 1.1.0. Proyecto independiente para Android 9 o posterior. La carpeta raíz del repositorio conserva iOS.

## Compilar

Abre esta carpeta Android en Android Studio. Usa SDK 35, JDK 17 y Gradle 8.11.1. Antes de abrir, si no tienes wrapper, ejecuta una vez `gradle wrapper --gradle-version 8.11.1` con esa versión instalada. También puedes ejecutar directamente desde Android:

```sh
gradle testDebugUnitTest assembleDebug lintDebug assembleRelease
```

La rama android ejecuta .github/workflows/android.yml. El artefacto Mosaico-Android contiene el APK de depuración para pruebas. Release queda sin firma. Conserva tu propia clave de firma fuera del repositorio para actualizaciones continuas. Distintas ejecuciones de CI pueden usar claves de depuración diferentes. Antes de retirar la app, exporta tu biblioteca y comprueba la copia. Desinstalar elimina los datos internos.

## Uso

- Toca una carpeta para filtrar, dos veces para abrir sus secciones y mantén pulsado para eliminar. Mantén pulsado un documento reciente para moverlo.
- En una nota toca Texto, selecciona palabras y elige formato. La lista alterna pendiente, completada y párrafo. Pulsa la paloma para recuperar los botones de adjuntos y lienzos.
- En el lienzo mueve el fondo para navegar, pellizca para ampliar y toca un objeto para ver sus controles. Dos toques abren el visor o editan la tarjeta. El menú de capas permite agrupar y conectar objetos seleccionados.
- En Configuración puedes elegir idioma, tema y transferir bibliotecas Android por ZIP. Importar genera copias con identificadores nuevos. El ZIP no está cifrado. No lo publiques. No es un archivo SwiftData ni una carpeta de sincronización iCloud.

## Diseño técnico

Kotlin, Compose Material 3 y EditText nativo para composición de texto. Store conserva documentos inmutables, 60 revisiones por documento en memoria y escribe instantáneas mediante AtomicFile en IO. El JSON versionado no contiene archivos binarios. Los originales se copian al almacenamiento interno por SHA-256. La app no solicita permisos de red ni de lectura global. El selector del sistema puede mostrar proveedores en la nube por decisión del usuario.

Las pruebas unitarias cubren geometría, orden, listas, vínculos, reimportación y tiempos de GIF. smoke.py usa exclusivamente un emulador limpio de CI y datos sintéticos.

## Límites conocidos

No hay sincronización bidireccional ni compatibilidad con el archivo iCloud de iOS. El historial es local a la sesión. El visor usa decodificadores Android y delega documentos a apps instaladas. El análisis GIF usa Movie y tiempos leídos del archivo. Verificar disposición de transparencia y tiempos mínimos en el dispositivo. No hay distribución avanzada de objetos. La importación de copias acepta hasta 32 MiB de metadatos y limita adjuntos a la mitad del espacio libre. Probar arrastre externo de imágenes y video en pantalla dividida, recuperación, IME chino, accesibilidad, rotaciones y grandes volúmenes antes de usar con datos únicos.

## 1.1.0-alpha02

La estrella se ensambla al arrancar y las vistas se abren con desplazamiento y fundido según la escala de animaciones del sistema. En la biblioteca, pulsa el icono de filtros para buscar en títulos o contenido, por tipo y fechas inclusivas. El intervalo rápido incluye hoy y los seis días anteriores.

El lienzo mantiene la proporción de los archivos nuevos y la transparencia PNG. Los cuatro tiradores mantienen fija la esquina opuesta. Los márgenes transparentes del propio PNG se conservan. El icono de película abre el GIF seleccionado o el más reciente. El visor incorpora tira de miniaturas, tiempos, velocidades, extracción y envío de fotogramas PNG. Movie puede interpretar los retardos muy breves de forma distinta según el dispositivo.
