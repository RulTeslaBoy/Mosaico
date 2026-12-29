# Validación

## 1.0.0 y 1.1.0

El [PR 8](https://github.com/RulTeslaBoy/Mosaico/pull/8) pasó [pruebas y compilación sin firma](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52408052185). El árbol de main en 9f099aa corresponde a esa entrega. La [ejecución posterior](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52430472463) terminó sin ejecutor y sin pasos.

En 1.1.0 pasaron las seis pruebas locales de `python3 scripts/test_ci.py`, que incluyen selección de simulador y paridad de 198 claves entre español, inglés y chino simplificado. Los dos intentos de [914c52e](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52431103578) terminaron sin ejecutor ni pasos de Xcode. No se ha verificado la compilación de esta versión.

Pendiente ejecutar XCTest en iPhone y iPad. Con dos dispositivos físicos, usar un proyecto de prueba con adjuntos en la misma carpeta privada de iCloud Drive. Esperar a que se descargue antes de sincronizar el segundo dispositivo. Comprobar las dos direcciones, cambios concurrentes, retorno al modo local y conservación de documentos sin proyecto.

## 0.3.1 — transformaciones del lienzo

[Actions 52327449814](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52327449814) verificó el commit 222a8e6: 15 pruebas unitarias, 3 de interfaz y compilación Release sin firma. Las pruebas UI realizan arrastre de tirador, giro, selección múltiple y movimiento con comprobación del desplazamiento común en claro y oscuro. Se inspeccionaron las capturas de los tres estados. Las pruebas puras cubren esquina fija bajo rotación, proporción, límites, cajas rotadas, ajuste a bordes/centros según zoom y selección. Las guías durante el gesto y la interacción con dos dedos necesitan validación adicional en iPhone físico. El PR #2 ya estaba integrado; la etiqueta v0.2.0 apunta al commit 6de230e. La tarea temporal de etiquetado se retiró del workflow después de verificar el ref remoto.\n

## 0.2.0

[02e6dd4](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52211465655) pasó 10 pruebas unitarias y 2 de interfaz, además de Release sin firma. Las dos capturas originales salieron claras. La prueba posterior fuerza el aspecto solo en Debug, usa datos temporales y comprueba el modo efectivo mediante accesibilidad.

Pruebas de historial, restauración de vínculos, reflujo y deshacer/rehacer en la interfaz. El flujo genera adjuntos de XCTest para inspeccionar los dos modos. Verificar manualmente contraste, arrastre largo, teclado chino, selección mixta y retorno de lienzo tras rotación. Consultar el resultado de Actions para la revisión actual.


## Evidencia de GitHub Actions

[Trabajo 161445615913](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52208212947/job/161445615913) del commit ae30239. Xcode 26.6 y Apple Swift 6.3.3 en modo Swift 6. El simulador iPhone 17 Pro Max con iOS 26.5 ejecutó siete pruebas unitarias y una de interfaz con cero fallos. Release para iOS genérico compiló sin firma. Esto no acredita instalación en hardware ni pruebas en el runtime 26.0.

En el arranque Core Data recuperó la ruta de Application Support. La revisión posterior crea esa carpeta antes de abrir el almacén persistente y sustituye el estilo obsoleto done de UIKit por prominent. Revisar el resultado de cada commit en el [PR 1](https://github.com/RulTeslaBoy/Mosaico/pull/1). Otros avisos de la primera ejecución afectan a orientaciones, metadatos opcionales de App Intents y el entorno Node de Actions.


## Entorno local original
Linux sin Swift, Xcode ni SDK de iOS. No se ejecutaron compilaciones Swift, simulador, pruebas XCTest ni instalación. Se realizó revisión estática de estructura, configuración, empaquetado y script Python de selección del simulador.

## Revisión sobre el ZIP de 0.1.0

El archivo de origen no contiene historial Git, resultados xcresult ni logs de Actions. La consulta de GitHub Actions para el commit inicial 2827414 devolvió cero ejecuciones. Los 26 archivos del commit coinciden con el contenido revisado. Esta revisión no atribuye diagnósticos a Xcode.

- Cuatro pruebas Python aprobadas con versiones simuladas de Xcode y dispositivos, incluidos los casos sin candidatos. Se comprobaron los dos YAML, las rutas de los targets y la sintaxis Bash de los pasos del workflow.
- La configuración conserva Swift 6.0, concurrencia estricta completa, iOS 26.0 y el esquema SwiftData V1. No hay migraciones ni dependencias nuevas.
- El workflow selecciona Xcode 26, registra versiones y dispositivos, y deja la firma predeterminada para el simulador. El build Release de dispositivo sigue sin firma.
- Para validar, abre un pull request de la rama contra main o ejecuta el workflow manualmente sobre la rama. Comprueba el SHA de la ejecución, los resultados de ambos targets de pruebas y el build Release. Revisa ios-validation para diagnosticar fallos. Un push a la rama de revisión por sí solo no dispara este workflow.

## Pruebas automatizadas incluidas
- Orden con IDs y límites.
- Transformación cámara mundo ↔ pantalla, zoom anclado y límites.
- Rango de selección UTF-16.
- Delays variables de animación.
- SwiftData en memoria; reordenamiento y eliminación de un bloque manteniendo el lienzo.
- Movimiento inválido sin modificar la fecha y eliminación del bloque seleccionado.
- GIF generado en prueba: dos frames con delays distintos; extracción PNG.
- UI: crear nota, añadir bloque y activar flechas.

## Lista de verificación manual en dispositivo

| Caso | Criterio de aceptación |
|---|---|
| Editor dinámico | escribir, borrar y pegar texto multilínea; crece/decrece sin scroll interno |
| IME chino | escribir con pinyin y elegir candidatos; no pierde ni duplica caracteres |
| Reordenar | mover primer/último y bloque intermedio; identidad y contenido conservados |
| Lienzo enlace | abrir uno existente en nota larga; cerrar, recuperar posición, selección y contenido |
| Lienzo | pan, zoom, mover elementos; volver a abrir conserva cámara/posiciones |
| Importación | JPEG PNG HEIC GIF WebP TIFF; comparar archivo original SHA-256, reabrir offline |
| GIF | 2+ frames, duración variable, transparencia, disposal 2/3, frames parciales; comparar PNG |
| Archivo dañado | muestra error; no borra biblioteca |
| Ciclo de vida | salir y reabrir app; guardar en background; no perder cambios |
| Accesibilidad | VoiceOver, modo oscuro, Reduce Motion, texto grande |
| Rendimiento | Instruments: tiempo de layout, main thread, memoria, frames por segundo |
| Backup | pendiente; no usar como repositorio único hasta validar restore |

Faltan mediciones de rendimiento en dispositivo físico.

## 0.3.2 · Primera verificación

[Actions 52356554518](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52356554518) del commit 94e17b6, Xcode 26.6 y Swift 6.3.3. Pasaron 18 pruebas unitarias y 3 de interfaz. Release de dispositivo sin firma compiló con advertencia sobre orientaciones. En las capturas se detectó un salto en la etiqueta de selección y solapamiento de la tarjeta de prueba con la flecha. Se ajustaron la distribución de controles y la posición del ejemplo de Debug. El resultado de este ajuste se registra por separado en el PR #4. Sin verificación en dispositivo físico.

La [validación final de 0.3.2](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52357947601) aprobó las 21 pruebas y Release sin firma. El PR #4 se integró en main.

## 0.3.3

CanvasArrangementTests comprueba grupos rígidos, rotación, separación, escala de datos, referencias de archivos y deshacer/rehacer. EditorUITests comprueba la alineación por centros y el número de imágenes al duplicar y deshacer en ambos modos. Verificar también manualmente en iPhone la respuesta de gestos con originales grandes.

[0.3.3 en Actions](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52361624982) superó 22 pruebas unitarias, 3 de interfaz y Release sin firma. El PR #5 está integrado.

## 0.4.0

ProjectSearchTests cubre palabras en varios campos, fechas inclusivas y modos de arrastre. EditorUITests recorre proyectos, filtros, tarjetas y el selector de modo en ambas apariencias. Consultar Actions para el resultado del commit vigente. Los archivos de ejemplo solo se cargan en pruebas de interfaz con almacenamiento en memoria.

## 0.4.1

Xcode no pudo comprobar los tipos de la vista completa del lienzo en la primera ejecución. Tras separar el panel, la superficie y el menú, [Actions 52393748910](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52393748910) verificó 15aef4a con Xcode 26.6 y Swift 6.3.3. Pasaron 29 pruebas unitarias y 5 de interfaz, incluida la inmovilidad al arrastrar con candado. Compiló Release sin firma con el aviso previo de orientaciones. Las pruebas posteriores de pinza, casilla y tamaño se registran por separado en el PR #7.

Ensayo en iPhone pendiente. Probar desde Fotos una imagen vertical, un PNG transparente, un GIF y un MOV. Comparar el GIF con el original, arrastrar desde Fotos con zoom distinto de 100 %, comprobar el lugar de caída y verificar la persistencia cerrando y reabriendo. Repetir una pinza iniciando el primer contacto dentro y fuera de un objeto.
