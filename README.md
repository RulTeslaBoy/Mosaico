> **Android** · En la rama `android`, abre [Android](Android/README.md) para compilar la aplicación nativa Kotlin. La documentación siguiente corresponde a la versión iOS.

# Mosaico · iOS 26

Repositorio maestro **1.1.0 en revisión** para una aplicación privada de notas por bloques y lienzos infinitos, sin IA, telemetría, cuentas ni servidor de datos. Nombre provisional: Mosaico. Lenguaje de interfaz: español.

## Editor 0.2.0

El diseño combina pestañas numeradas, controles circulares, tipografía de sistema y rojo adaptativo sobre fondo blanco o negro. Pulsa **Organizar** y arrastra el asa izquierda sobre el bloque cuya posición quieres ocupar, o usa las flechas. Selecciona texto para aplicar negrita, cursiva, subrayado, tachado o tamaño de encabezado desde el teclado.

Las flechas curvas deshacen y rehacen las últimas 60 operaciones de la nota abierta. El historial se descarta al salir del editor. La cámara y las ediciones internas de un lienzo son independientes. El esquema SwiftData permanece en V1.

Consulta [Validación](Documentation/VALIDATION.md) y el resultado de Actions del commit actual. La compilación de dispositivo no está firmada.

## Inicio desde Windows

1. Descomprime el ZIP. La carpeta raíz contiene `project.yml`, `.github/` y el código.
2. Crea un repositorio privado de GitHub vacío. Sube el contenido completo (incluido `.github`); no subas certificados ni datos personales.
3. Desde Git, en la carpeta del proyecto:

```sh
git init
git add .
git commit -m "Initial Mosaico iOS source"
git branch -M main
git remote add origin https://github.com/TU_USUARIO/TU_REPO.git
git push -u origin main
```

4. En GitHub abre **Actions → iOS — compile and test**. Comprueba el resultado y descarga el artefacto `ios-validation` si necesitas revisar errores. El runner macOS 26 genera el proyecto mediante XcodeGen, selecciona un simulador iPhone 26 y ejecuta pruebas y una compilación de dispositivo sin firma. La facturación de runners macOS depende de tu plan/cuota; compruébala antes de ejecutar.
5. Si aparecen fallos, compártelos con Codex para iterar. No hay IPA instalable ni firma configurada. Consulta [distribución](Documentation/DISTRIBUTION.md).

## En un entorno macOS con Xcode 26

```sh
brew install xcodegen
xcodegen generate
open Mosaico.xcodeproj
```

El archivo `project.yml` es la fuente de verdad; el .xcodeproj se genera y no se versiona. No existen dependencias de terceros en tiempo de ejecución. XcodeGen debe instalarse en cada entorno de compilación.

## Organización

- `App/`: arranque y contenedor de persistencia.
- `Core/`: entidades SwiftData V1, migraciones, orden y navegación.
- `DesignSystem/`: color, superficies y animación.
- `Features/`: biblioteca, editor, lienzo y visor.
- `Services/`: almacenamiento, SHA-256 y decodificación ImageIO.
- `Tests/`, `UITests/`: pruebas de modelo, cámara, GIF y flujo de creación.
- `Documentation/`: arquitectura, alcance, distribución y verificación.
- `AGENTS.md`: reglas permanentes para Codex.

## Documentación

- [Arquitectura](Documentation/ARCHITECTURE.md)
- [Estado y roadmap](Documentation/STATUS.md)
- [Distribución privada](Documentation/DISTRIBUTION.md)
- [Validación](Documentation/VALIDATION.md)

Backup/exportación completa todavía pendiente. No uses esta alpha como único almacén de información importante. No hay licencia de publicación automática; conserva el repositorio privado.

### Lienzo y visor

Al organizar bloques, las herramientas mantienen un área de 44 puntos sin círculos. La miniatura y el título del lienzo comparten un solo borde. En el lienzo, usa + y − para ajustar el zoom o toca el porcentaje para volver al origen. En el visor GIF, elige un fotograma con la tira, las flechas o el deslizador y pulsa **Extraer PNG** para compartirlo.

### Transformaciones del lienzo (0.3.1)

Toca un objeto para mostrar cuatro tiradores de esquina y un control de giro superior. Las imágenes conservan su proporción y el texto permite ajustar ancho y alto. El tirador mantiene fija la esquina opuesta incluso al girar. El giro se aproxima a intervalos de 15 grados cuando está cerca de ellos. Con selección múltiple activa, toca objetos para añadirlos o quitarlos y arrastra cualquiera de los seleccionados para mover el conjunto. El menú permite seleccionar todo y activar o desactivar las guías de bordes y centros. Los tiradores se muestran cuando el objeto tiene al menos 68 puntos de lado en pantalla; acércate para manipular objetos pequeños.

## Lienzo 0.3.2

Activa la selección múltiple y toca dos objetos. En **Opciones de selección** puedes conectarlos con una línea o flecha y agruparlos. La flecha va de la capa inferior a la superior. Usa **Flecha inversa** para cambiar el sentido. Arrastra una esquina para escalar el conjunto o el tirador superior para girarlo. **Capas** permite ordenar objetos y quitar conexiones. El visor de encuadre centra el contenido. Las flechas curvas recuperan hasta 40 cambios del lienzo abierto.

## Organización del lienzo 0.3.3

Selecciona dos objetos o grupos y abre **Opciones de selección → Alinear y distribuir**. Alinea los bordes o los centros. Con tres o más unidades puedes igualar los espacios en horizontal o vertical. Si falta espacio, la selección se extiende hacia la derecha o hacia abajo. Un grupo se desplaza como una sola pieza.

**Duplicar** crea una copia seleccionada a 24 puntos hacia abajo y a la derecha. Conserva los grupos y conexiones internos y comparte los archivos originales. Puedes deshacer cada operación en un paso.

## Inicio y alineación 0.4.0

Cada carpeta existente es un proyecto. Elige su ficha para ver sus notas y lienzos por última actualización. Crea contenido con **+** o mantén pulsado un archivo y elige **Mover a proyecto**. **Todos** también incluye los archivos sin proyecto.

Busca palabras en títulos, bloques de texto y tarjetas. El botón de filtros permite exigir todas las palabras o cualquiera, buscar solo en títulos y combinar tipo y fechas de modificación. Los límites incluyen ambos días según el calendario local.

En el lienzo, toca **Magnético** para pasar a **Libre** y viceversa. El primero atrae el borde de la selección a los bordes de otros objetos a siete puntos de pantalla o menos. El segundo permite arrastrar sin corrección. El ajuste se recuerda en el dispositivo. Los comandos de alineación manual por centro siguen disponibles.

## Mosaico 0.4.1

- Toca dos veces un proyecto para recorrer sus bloques. Mantén pulsado para abrirlos o borrar el proyecto conservando las notas y los lienzos en Todos.
- En el teclado del bloque de texto, pulsa el valor en puntos (1–48) o el icono de tareas. La lista se aplica a las líneas seleccionadas. Toca una casilla para cambiar su estado y vuelve a usar el icono para quitar las casillas.
- Usa Fotos, GIF y videos desde Añadir bloque o desde el menú de importación del lienzo. También puedes arrastrar archivos compatibles al lienzo. El botón de película abre el visor del recurso seleccionado. Los GIF permiten análisis por fotograma y los videos se reproducen con AVKit.
- El candado inferior inmoviliza la selección. Si la selección incluye objetos bloqueados, púlsalo para desbloquearlos. Al tocar con dos dedos se cancela el desplazamiento del objeto. Las imágenes conservan la proporción original y la transparencia.

## Icono de Mosaico

El catálogo App/Assets.xcassets incluye AppIcon. El [original editable](Documentation/Design/Mosaico_Estrella.svg) queda fuera del paquete de la app. Para actualizarlo, exporta un PNG RGB opaco de 1024 × 1024 px con el mismo nombre y regenera el proyecto con `xcodegen generate`.

## 1.0.0 · Proyectos y tareas

Abre el proyecto con doble toque. En sus cuatro secciones, usa Seleccionar para eliminar varios elementos. Seleccionar una nota incluye todos sus bloques. Desde el menú de pulsación larga puedes borrar solo la carpeta o también su contenido. La eliminación es permanente. Los originales importados y los lienzos enlazados desde otras notas fuera del proyecto se conservan.

En el teclado, Aa contiene el tamaño y formatos adicionales. Retorno crea una tarea sin marcar dentro de una lista. Retorno en una tarea vacía permite continuar como texto normal. La palomita cierra el teclado.

## 1.1.0 · iPhone y iPad

El botón + junto a Seleccionar crea una nota o un lienzo en el proyecto abierto. Desde el engrane de inicio cambia el idioma (español, inglés o chino simplificado) y el aspecto (sistema, claro u oscuro). En ventanas anchas, los recientes forman una cuadrícula y el índice del proyecto usa dos columnas.

### Sincronización manual con iCloud Drive

En Configuración → Sincronizar proyectos, selecciona una carpeta privada vacía de iCloud Drive. Espera a que Archivos termine de subirla y selecciona la misma carpeta en el otro equipo. Repite después de editar y antes de cambiar de dispositivo. El selector también permite carpetas locales, que no se transfieren por iCloud. No uses carpetas públicas o compartidas. Se guardan documentos y medios sin cifrado adicional de la aplicación.

Se intercambian todos los proyectos. Las notas y lienzos sin carpeta se quedan en el dispositivo. Los enlaces a un lienzo sin proyecto dependen de que exista también en el otro dispositivo. Eliminar un documento completo no propaga su eliminación, pero editar o quitar bloques de una nota sí se refleja en ella. Si se edita un mismo documento en ambos equipos, se detiene el intercambio. Conserva una copia de ambas versiones y concilia los cambios antes de reintentar. No es una copia de seguridad.
