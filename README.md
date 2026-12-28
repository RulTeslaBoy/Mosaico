# Mosaico · iOS 26

Repositorio maestro **0.1.0-alpha** para una aplicación privada de notas por bloques y lienzos infinitos, sin IA, telemetría, cuentas ni servidor de datos. Nombre provisional: Mosaico. Lenguaje de interfaz: español.

**Estado.** En la [ejecución 52208212947](https://github.com/RulTeslaBoy/Mosaico/actions/runs/52208212947), el commit ae30239 superó ocho pruebas en simulador y compiló en Release sin firma. Falta validar en un iPhone físico.

## Revisión 0.1.0

Rama de revisión `fix/stabilize-0.1.0` basada en el commit inicial de GitHub `2827414`. Los resultados y límites se registran en [Validación](Documentation/VALIDATION.md). Ejecuta `python3 scripts/test_ci.py` para comprobar los selectores sin Xcode.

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
