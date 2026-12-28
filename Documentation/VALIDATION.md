# Validación

## Entorno de entrega
Linux sin Swift, Xcode ni SDK de iOS. No se ejecutaron compilaciones Swift, simulador, pruebas XCTest ni instalación. Se realizó revisión estática de estructura, configuración, empaquetado y script Python de selección del simulador.

## Pruebas automatizadas incluidas (por ejecutar en CI)
- Orden con IDs y límites.
- Transformación cámara mundo ↔ pantalla, zoom anclado y límites.
- Rango de selección UTF-16.
- Delays variables de animación.
- SwiftData en memoria; reordenamiento y eliminación de un bloque manteniendo el lienzo.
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

No hay métricas medidas hasta recibir resultados de un entorno macOS o dispositivo.
