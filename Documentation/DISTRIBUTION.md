# Desarrollo y distribución sin Mac

## Compilación ≠ instalación

GitHub Actions usa macOS 26 (Xcode 26) para generar el proyecto, compilar código y ejecutar el simulador. Las compilaciones son **sin firma**. El artefacto contiene logs/resultados de prueba, no una IPA instalable y no se sube ninguna nota del usuario.

Para instalar en tu iPhone necesitas firmar con un método Apple autorizado. La ruta recomendada sin Mac propia es TestFlight mediante una membresía Apple Developer Program activa y un backend de CI macOS que firme el archive. TestFlight no requiere publicación pública, pero cada compilación de prueba caduca tras 90 días. La membresía suele ser anual y de pago; comprueba precio de tu país y condiciones actuales antes de contratar.

## Pasos posteriores (pendientes de ejecutar)

1. Crear o recuperar Apple Developer Program y App Store Connect; reservar un identificador de bundle único en tu equipo (reemplazar mx.personal.mosaico del project.yml).
2. Crear la app en App Store Connect sin publicarla. Configurar icono, versión, build y requisitos vigentes.
3. Configurar CI de firma con certificados, perfiles y llave de App Store Connect según tu cuenta. Preferir secretos del repositorio y firma administrada; nunca pegar credenciales en chat, código o logs. No se incluye un workflow de distribución con credenciales supuestas.
4. Generar archive con firma y exportar/upload mediante flujo oficial de Xcode o herramienta CI autorizada. Hacer validación de App Store Connect.
5. Añadir tu cuenta como tester interno en TestFlight y aceptar la invitación en iPhone. Aumentar CURRENT_PROJECT_VERSION en cada subida.
6. Mantener el mismo bundle ID y equipo para cada actualización, verificar conservación de contenedor antes de instalar. No desinstalar si contiene información no respaldada.

Una alternativa es una Mac prestada/remota con Xcode y firma personal gratuita para tu propio dispositivo, con vigencia limitada de profiles de desarrollo. Requiere acceso a un host macOS y al dispositivo para completar el flujo; GitHub Actions sin firma no sustituye esto.

## Fuentes oficiales

- https://developer.apple.com/programs/
- https://developer.apple.com/testflight/
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview
- https://blog.github.com/changelog/2026-02-26-macos-26-is-now-generally-available-for-github-hosted-runners/
- https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md

No se crea ni modifica una cuenta, repositorio remoto o suscripción como parte de esta entrega.
