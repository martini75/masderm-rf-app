# Compilar la app sin Mac

La app es SwiftUI nativa, así que solo se compila con Xcode, que solo existe en macOS.
En LongevityOS se usaba Expo (Expo Go y EAS Build), pero eso sirve para apps React Native, no para Swift.
Aquí el Mac lo pone GitHub Actions: cada push compila la app en un Mac de GitHub.

## 1. Compilación automática (ya funciona, gratis)

Workflow `Compilar iOS` (`.github/workflows/ios-build.yml`). Se lanza en cada push a `main`,
en cada pull request y a mano desde la pestaña **Actions**.

- Pasa los tests del núcleo `MasdermKit` en Linux.
- Genera el proyecto con XcodeGen y compila la app para el simulador y para iPhone.
- Deja un **.ipa sin firmar** como artefacto (`MasdermRF-sin-firmar-ipa`), en la página de la ejecución.

Mientras el repositorio sea público, los minutos de Mac de GitHub Actions son gratis.
En un repositorio privado cada minuto de macOS gasta 10 de la cuota gratuita (2.000 al mes, unos 200 de Mac).

## 2. Probarla en tu iPhone desde Windows, sin pagar (opción A)

1. Descarga el artefacto `MasdermRF-sin-firmar-ipa` de la última ejecución en verde y descomprímelo.
2. Instala [Sideloadly](https://sideloadly.io) en Windows (necesita iTunes y iCloud de la web de Apple, no los de Microsoft Store).
3. Conecta el iPhone por cable, arrastra el `.ipa` a Sideloadly y entra con tu Apple ID.
4. En el iPhone: Ajustes > General > VPN y gestión de dispositivos > confiar en tu Apple ID.
   En iOS 16 o posterior activa también Ajustes > Privacidad y seguridad > Modo desarrollador.

Con un Apple ID gratuito la app caduca a los 7 días y hay que volver a instalarla.

## 3. TestFlight (opción B, la buena para enseñarla a Masderm)

Requiere el Apple Developer Program (99 €/año). La app se instala desde TestFlight,
dura 90 días por versión y se puede invitar a otras personas (por ejemplo, a Masderm).

Pasos, todos desde el navegador:

1. Darse de alta en [developer.apple.com/programs](https://developer.apple.com/programs/).
2. En [App Store Connect](https://appstoreconnect.apple.com) > Apps > **+** crear la app con el bundle ID `com.sharifjano.masdermrf`.
3. App Store Connect > Usuarios y acceso > Integraciones > Claves de API de App Store Connect:
   crear una clave con rol **Admin** y descargar el `.p8` (solo se descarga una vez).
4. En GitHub, Settings > Secrets and variables > Actions, crear:
   - `APPLE_TEAM_ID`: el Team ID (Membership en developer.apple.com).
   - `ASC_KEY_ID` y `ASC_ISSUER_ID`: los que muestra la página de la clave.
   - `ASC_KEY_P8_BASE64`: el `.p8` en base64. En PowerShell:
     `[Convert]::ToBase64String([IO.File]::ReadAllBytes("AuthKey_XXXX.p8"))`
5. Actions > **Subir a TestFlight** > Run workflow. La firma la gestiona Apple en la nube con esa clave.
   Desde que hay actualizaciones automáticas, además se lanza solo en cada push a `main` que cambie la app
   (ver [ACTUALIZACIONES.md](ACTUALIZACIONES.md)).

La app se compila sin firmar y se firma al exportarla, con el certificado de distribución que guarda Apple.
Por eso las subidas no crean ni revocan certificados de desarrollo en la cuenta. Para probar un cambio en la
firma sin subir nada a TestFlight: Run workflow con **solo_probar** marcado.

El icono actual (`App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png`) es provisional:
cámbialo por uno definitivo de 1024×1024, sin transparencia.
