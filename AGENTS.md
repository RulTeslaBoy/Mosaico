# Instrucciones permanentes de desarrollo

- Aplicación nativa iPhone iOS 26+, Swift 6, SwiftUI + UIKit/TextKit 2, SwiftData y archivos locales. No PWA, IA, telemetría ni backend.
- Conservar IDs de documentos y bloques, versiones de esquema/payload y vínculos independientes. No borrar originales al eliminar un bloque.
- Mantener el código modular: App, Core, DesignSystem, Features, Services. Modelos/estado UI y ModelContext en MainActor; operaciones de disco y decodificación mediante actores.
- No añadir dependencias de runtime sin justificación y aprobación. XcodeGen solo es una herramienta de generación de proyecto.
- No sobrescribir el UITextView durante composición IME; altura según ancho/contenido, sin desplazamiento interno.
- Reordenar sin reemplazar bloques; persistir el orden y probar límites. Respetar selección UTF-16 y posición de lectura.
- Lienzo con coordenadas de mundo, cámara, zoom limitado y descarte de objetos fuera de viewport. No persistir cada tick de gestos.
- Conservar originales, no guardar binarios multimedia en SwiftData. Importación por copia, hash SHA-256 e índices de referencia. No limpiar archivos sin comprobar referencias.
- GIF: respetar delays por frame; decodificar a demanda, evitar cargar toda la animación en memoria; verificar transparencia/disposal antes de declarar soporte completo.
- Interfaz minimalista en español, Dynamic Type, VoiceOver, modo claro/oscuro, Reduce Motion. Área táctil de 44 pt cuando sea posible.
- Nunca exponer credenciales, certificados, notas ni archivos personales a CI. No agregar secretos al repositorio.
- Validación: ejecutar pruebas de unidad, UI y build de dispositivo con workflow; documentar errores y no afirmar que se compiló sin un resultado real.
- Cambios pequeños, revisables; antes de migraciones conservar copia del store y probar desde una versión anterior. No restablecer la base de datos en caso de error.
- Mantener README y Documentation/STATUS.md al día con implementado, pendiente y verificado. No marcar funcionalidades como terminadas sin evidencia.
