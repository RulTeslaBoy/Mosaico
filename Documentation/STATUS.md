> **Android alpha02** · Intro de mosaico, navegación animada, filtros, cuatro tiradores y analizador de GIF. Consultar la ejecución Android del commit correspondiente para validación.

> **Android** · El proyecto Kotlin se mantiene en [Android](../Android/README.md). Las pruebas Android se ejecutan en el workflow Android, separado de iOS.

# Estado de funcionalidades — 1.1.0 en revisión

El commit ae30239 compiló en CI. El alcance verificado figura en [Validación](VALIDATION.md). Las funciones restantes requieren pruebas manuales.

| Módulo | Implementado en código | Pendiente / validación |
|---|---|---|
| Biblioteca | proyectos, notas y lienzos, traslado entre proyectos, búsqueda por palabras y fechas | mover/renombrar/eliminar carpetas, etiquetas, favoritos, búsqueda indexada |
| Editor | bloques texto, imagen, documento, enlace a lienzo; altura dinámica; RTF con negrita, cursiva, subrayado, tachado y tamaño de encabezado | listas, tablas, formato avanzado, hipervínculos inline, PhotosPicker, IME/Dynamic Type en iPhone |
| Orden | flechas arriba/abajo, arrastre por asa, animación e historial de 60 operaciones por sesión | historial global, inserción intermedia |
| Lienzo vinculado | crear o elegir lienzo existente, miniatura esquemática, cierre y ancla por ID y distancia local | precisión de scroll y selección en pruebas reales, enlaces desde lienzo a notas/lienzos |
| Lienzo | cámara, selección, tiradores, giro, capas, grupos, conexiones, historial, guías, alineación, distribución y duplicación | dibujo, exportación y mediciones en dispositivo |
| Multimedia | importación Archivos, miniaturas, metadatos, Quick Look, video, zoom básico | validación formatos JPG PNG HEIC TIFF WebP SVG AVIF PDF MP4/MOV; SVG mediante Quick Look si disponible; no codecs añadidos |
| GIF | conteo, slider, avance/retroceso, duración por frame, reproducción, velocidad, tira de miniaturas pausada, extracción PNG | onion skin, compositing disposal y transparencia, rendimiento/timing |
| Datos | esquema V1, guardado local, SHA-256, vínculos no propietarios | backup/restauración portable, limpieza controlada de huérfanos y migración real V2 |
| UX | UI en español, semántica sistema, modo claro/oscuro, Reduce Motion y algunas etiquetas accesibles | diseño final, icono App Store, VoiceOver completo, mediciones de rendimiento |
| CI | XcodeGen, workflow macOS 26, pruebas unitarias/UI y build de dispositivo sin firma | validación de cambios posteriores, configuración firma/TestFlight y pruebas manuales |

## Revisión local de estabilización

Se mantiene el esquema V1. Se ajustaron el aislamiento de la respuesta háptica, la selección de texto al borrar bloques, los movimientos fuera de rango y la cancelación del visor. Se reforzaron las pruebas Swift y la selección de Xcode. Pasaron cuatro pruebas Python con datos simulados. Xcode y XCTest validaron ae30239 en CI.

## Roadmap de puertas de calidad

1. Conservar las pruebas de CI en verde y revisar los avisos de compilación en cada cambio.
2. Probar editor en iPhone: texto corto/largo, chino IME, selección, teclado, 20+ bloques, retorno de lienzo, persistencia.
3. Probar GIF variados (delays, transparencia, disposal, paletas, animaciones largas) y comparar frames con un decodificador de referencia. Implementar composición manual si ImageIO no ofrece frames completos correctos.
4. Backup/restore verificado y manejo de errores de origen/destino. Añadir PhotosPicker e pruebas de historial con archivos grandes.
5. Medir canvas con 100/500/1000 elementos, imágenes grandes, rotación, memoria, jerarquía y accesibilidad.
6. Añadir herramientas creativas (conectores, swatches, retículas, marcos, escritura) solo después de estabilidad.
7. Configurar firma privada y TestFlight; no usar la alpha para almacenar información irremplazable.

## Revisión visual del editor, el lienzo y el visor

El borde de los bloques con vista previa pertenece a la fila. La pinza toma como referencia el punto inicial del gesto. La barra de zoom y los controles del GIF comparten iconos sin contornos circulares. Quick Look y AVKit mantienen sus controles nativos. La prueba de interfaz usa en Debug un GIF sintético de doce cuadros, una nota y un lienzo en memoria. Verificar en el artefacto de Actions las capturas del editor, del lienzo y del visor en ambos modos.

## Fase 0.3.1

Transformaciones calculadas en coordenadas de mundo y previsualizadas mediante GestureState. Se guarda SwiftData al terminar el gesto, con los campos existentes de centro, tamaño y rotación. Selección múltiple temporal, movimiento conjunto y guías de alineación de cajas delimitadoras (bordes y centros, tolerancia de siete puntos de pantalla). Se conserva la proporción de imagen y la esquina opuesta; rotación suave con ajuste de ángulo cercano. La selección conjunta todavía no transforma las dimensiones ni la rotación del conjunto. Agrupación persistente, capas, conectores e historial del lienzo corresponden a 0.3.2. Se añadieron pruebas puras y una prueba UI de tiradores, giro y selección.

## Fase 0.3.2 integrada

Implementados panel de capas, grupos planos, escala y giro conjuntos, conexiones rectas, historial de objetos por sesión y encuadre limitado a 15–600 %. El historial excluye cámara y título. Agrupar una selección que incluye grupos sustituye esos grupos por uno solo. Los conectores se dibujan detrás de los objetos y se ocultan si los extremos se superponen en el trayecto. Sin migración del esquema V1. Pendientes de validación en dispositivo físico los gestos, accesibilidad y consumo de memoria en lienzos grandes. Consultar el resultado de Actions del PR para la validación automatizada.

## Fase 0.3.3 en revisión

Alineación y distribución por límites rotados y duplicación de selecciones. Las pruebas de geometría cubren 100, 500 y 1000 objetos sintéticos. No miden memoria, latencia ni fluidez de la interfaz en iPhone. Consultar el commit vigente en Actions para conocer los resultados.

## 0.4.0 en revisión

Inicio por proyectos con miniaturas, filtros de modificación y búsqueda local. Los filtros se combinan dentro del proyecto activo. Se conserva el esquema V1 y la fecha updatedAt existente, que puede cambiar al guardar la cámara. Sin OCR, índice de adjuntos ni búsqueda por fecha de creación. La atracción durante el arrastre usa los extremos de la caja envolvente de la selección, incluidos los objetos girados. Pendientes pruebas físicas de rendimiento y accesibilidad.

## 0.4.1 en revisión

Selector de Fotos, arrastre al lienzo, imágenes sin fondo añadido, acceso al visor, bloqueo persistente, cancelación multitáctil, marcos de texto, tamaño y tareas, navegación a bloques y eliminación de proyectos sin borrar su contenido. El área táctil usa el rectángulo rotado del archivo, incluidos los píxeles transparentes interiores. Probar en dispositivo los gestos simultáneos y los proveedores de archivos de Fotos e iCloud. El análisis de video fotograma a fotograma queda pendiente.

## Identidad visual · 0.4.1 (8)

Icono de estrella de ocho puntas en dos rojos sobre blanco. Se usa el mismo recurso base para ambos modos. La prueba de integración comprueba el icono principal del paquete generado.

## 1.0.0 (9) en revisión

Índice por tipo, borrado múltiple y de proyecto con confirmación. Se retiran los vínculos locales al quitar un lienzo propio. Los externos se conservan. El índice cuenta cada lienzo propio una sola vez. Teclado compacto y continuación de tareas. La estrella del catálogo aparece al iniciar la vista raíz con una transición breve que respeta Reducir movimiento. Pendiente validar en dispositivo físico y comprobar el flujo de copia de seguridad antes de usar datos irremplazables.

## 1.1.0 en revisión

App universal, creación dentro del proyecto y ajustes persistentes. Sincronización manual en carpeta elegida por el usuario con SwiftData V1 local. Pendiente la validación de transferencia real entre dos equipos con una cuenta de iCloud. No hay sincronización automática ni combinación de cambios simultáneos en un mismo documento.
