# Arquitectura técnica

## Decisiones
MVVM por feature con Observation y flujo de eventos: View → ViewModel → ModelContext/servicio → estado observado. No se agrega una capa de abstracción de repositorio para cada entidad: SwiftData ya resuelve consultas en listas y un contexto local. Se extraen operaciones especiales (orden, archivos, cámara, decodificación) para facilitar pruebas y evolución.

Swift 6; UI y contexto en MainActor; actores AssetStorage e ImageDecoder encapsulan trabajo de disco y decodificación. No compartir modelos SwiftData entre actores: se transmiten URLs, valores y resultados inmutables. CGImage se empaqueta como @unchecked Sendable porque la representación es inmutable; revisar al introducir buffers mutables.

## Modelo V1

| Modelo | Propósito / ownership |
|---|---|
| Folder | Carpeta con parentID reservado para jerarquías futuras. |
| Note | UUID, título, carpeta, fechas, estado de lectura y relación 1:N a Block. |
| Block | UUID, kindRaw, sortOrder, texto indexable por búsqueda local, richText RTF opcional, payloadVersion, assetID / targetBoardID no propietarios. |
| Board | Lienzo independiente, cámara persistida, relación 1:N a BoardElement. |
| BoardElement | Coordenadas en mundo, ancho, alto, rotación y zIndex; texto o assetID. |
| Asset | UUID, hash SHA-256 único, nombre, ruta relativa, tipo UTType, bytes. |

Relaciones persistentes de contención con cascada: Note → Block y Board → BoardElement. Vínculos por ID no propietarios: borrar bloque no borra un lienzo ni archivo. Al no implementar borrado de lienzos/archivos todavía, no hay borrado accidental por referencia. Si un ID no existe, el editor muestra estado no disponible. No hay entidad DocumentLink separada en V1: el UUID del bloque identifica el enlace y posibilita consultas inversas. Las referencias a documentos desde lienzos se añadirán más adelante.

V1 guarda texto y campos frecuentes explícitos en lugar de un blob JSON opaco; payloadVersion permite evolucionar el contenido específico (RTF u otros futuros payloads) y kindRaw preserva tipos desconocidos. La migración SwiftData se declara aunque no hay una versión previa. Antes de V2, congelar V1, crear esquema nuevo y etapa comprobada; no editar destructivamente un modelo distribuido.

## Editor y navegación

- UITextView con TextKit 2, sin scroll interno, medición por sizeThatFits; el ScrollView exterior es el único desplazamiento. No se reasigna attributedText mientras el editor es first responder; las composiciones IME quedan en UIKit.
- Selección expresada en UTF-16; se conserva el ID y rango; no se fuerza la apertura del teclado al regresar.
- Al abrir lienzo/archivo, se captura el offset del editor y se presenta una vista fullScreenCover, manteniendo el editor montado. Al cerrar se aplica ScrollPosition.scrollTo(y:). Se guarda el offset al salir y al ir a segundo plano.
- Las flechas intercambian vecinos y vuelven a asignar índices espaciados en una sola operación. Para una nota individual la complejidad O(n) es aceptable; evitar optimización innecesaria. Se conserva la identidad SwiftUI por UUID. El arrastre y las flechas comparten el mismo comando. Se conservan 60 acciones inversas por sesión, con agrupación de escritura por bloque durante 650 ms y separación de cambios de formato. Se preservan los UUID y vínculos en las eliminaciones reversibles.
- Cambios de texto tienen debounce de 400 ms y guardado explícito al salir; operaciones estructurales guardan enseguida. No se silencia un error de guardado. La carga inicial fallida no reinicia ni borra el store.

Restauración exacta requiere validación real con notas largas, teclado, rotación y tamaños dinámicos. UserDefaults almacena el UUID de bloque y la distancia a su borde superior por nota. Al cambiar el diseño se usa esa ancla, con el desplazamiento absoluto como respaldo.

## Lienzo

Transformación: screen = (world - cameraCenter) × scale + viewportCenter. Zoom 0.15…6. Pan en pantalla convertido a coordenadas mundo. Cuadrícula dibujada con SwiftUI.Canvas (renderizado nativo), elementos visibles en ZStack con descarte por rectángulo extendido. Para V1 el filtro lineal es deliberado; un índice espacial o niveles de detalle se justifican con mediciones. Vista previa de enlace usa cajas derivadas de los elementos, no captura fotográfica. Gestos actuales: arrastrar fondo para pan, pinza anclada al inicio del gesto, arrastrar tarjeta, doble toque abrir. No se guardan cambios de cámara durante cada tick. No hay Metal.
 
## Archivos y multimedia

Application Support/MosaicoAssets contiene copias originales. Se importa desde Archivos con security scoped URL, copia local y cálculo SHA-256 por chunks de 1 MiB. AssetRepository registra metadatos deduplicados; los archivos se renombran por hash y extensión segura. Si el mismo contenido llega con distinta extensión, pueden quedar copias huérfanas; nunca se purgan automáticamente. No hay transacción atómica entre store y filesystem: conservar huérfanos tras fallos es preferible a perder originales.

ImageIO obtiene metadata y decodifica un frame a demanda con miniatura limitada; no hay caché persistente ni precarga total. Tira horizontal lazy de miniaturas disponible en pausa. GIF usa delay sin clamp si existe, luego delay normal; fallback 100 ms cuando no hay valor positivo. Se reproduce en bucle a velocidad ajustable; el tiempo de decodificación puede afectar precisión, no es un reproductor de referencia temporal exacta. APNG se intenta leer con metadata nativa; WebP animado, disposiciones parciales y transparencia dependen de verificación de ImageIO. Exportación PNG usa frame original. Quick Look permite abrir documentos compatibles y actúa como fallback de imágenes no reconocidas; AVKit reproduce videos. No se afirma que cada codec/contenedor esté soportado.

## Rendimiento y privacidad

- Sin red en la aplicación, sin IA, sin SDK de analítica, sin CloudKit.
- No se cargan todos los fotogramas ni originales simultáneamente. Las miniaturas se generan asíncronamente. Futuro: cache LRU, límites de pixeles al exportar, cancelación y manejo de archivos enormes.
- Animación spring en cambios estructurales, no por pulsación del teclado. Respeta Reduce Motion. Interfaz basada en colores semánticos de sistema y SF Symbols.
- Los archivos temporales de exportación son privados en el sandbox; limpieza periódica pendiente. Backup completo con manifiesto, verificación de hashes y restauración transaccional es requisito previo para uso intensivo.

## Relaciones de lienzo 0.3.2

BoardElement conserva su esquema. Los registros group.v1, arrow.v1 y line.v1 contienen en text UUID separados por comas, en orden de origen a destino para las flechas. Board.objects filtra los elementos gráficos y Board.relations interpreta estos registros. La eliminación de un objeto retira sus relaciones en la misma operación. Una versión anterior podría mostrar las referencias como tarjetas, por lo que se desaconseja volver a abrir el lienzo con versiones anteriores. CanvasHistory conserva hasta 40 estados anteriores, sin archivos binarios, y restaura por UUID. Las transformaciones operan en coordenadas del mundo y solo se guardan al soltar.

## Entrada y edición 0.4.1

MediaTransfer recibe representaciones de archivo de Fotos y de arrastrar y soltar. Copia el recurso durante la vigencia de la URL del proveedor mediante AssetStorage. ImageIO considera la orientación y AVFoundation genera la portada de video. El lienzo adapta la caja antigua al contenido sin reescribir su tamaño durante la carga. El área táctil se calcula aplicando la inversa de la cámara y del giro al punto inicial.

Cada registro lock.v1 refiere a un UUID por su campo text. El historial del tablero incluye los candados y la eliminación de un objeto retira su registro. La cancelación de gestos dura hasta el siguiente contacto independiente. Las listas se guardan como prefijos de texto con atributos RTF. Las rutas a bloques resuelven identificadores de nota y bloque, sin alterar los vínculos guardados.

## 1.1.0

ProjectSync toma una instantánea de proyectos por UUID, con entradas ordenadas por UUID y medios referenciados por SHA-256. DriveFolder coordina el manifiesto versionado y copia archivos fuera del actor principal. Los archivos recibidos pasan por AssetStorage y se verifica su hash. Las referencias de medios se traducen a identificadores locales. La comparación usa huellas de la última sincronización por dispositivo y carpeta. El modelo valida la instantánea local antes de aplicar cambios y guarda las huellas después del guardado. La posición de lectura, la cámara, las fechas locales y las preferencias no se sincronizan.
