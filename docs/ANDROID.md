# Versión de Android

App nativa en Kotlin y Jetpack Compose, en `android/`. Comparte con la de iPhone los textos y las fotos
(`App/Resources`), que se copian al compilar: se editan una sola vez.

| Carpeta | Qué contiene |
|---|---|
| `android/kit` | Las reglas: seguridad, planes, descanso, progreso y sesión. Es MasdermKit pasado a Kotlin, con sus mismas pruebas |
| `android/app` | Pantallas, recordatorios, avisos de la sesión y datos guardados |
| `android/pruebas` | Recorrido en un emulador, tocando la pantalla |

**Si cambia una regla en `MasdermKit`, hay que cambiarla también en `android/kit`, con su prueba.**

## Compilar y probar

Hace falta Java 21 y el SDK de Android 37.1. No hace falta un Mac.

```bash
cd android
./gradlew :kit:test :app:testDebugUnitTest      # reglas y pantallas
./gradlew :app:testDebugUnitTest -Pcapturas=/tmp/capturas   # además guarda las pantallas
```

El workflow «Android» hace lo mismo en cada PR y prueba la app en dos emuladores (Android 8 y Android 16).
No publica nada, y los cambios que solo tocan `android/` no suben ninguna versión a TestFlight.

## Hacer el instalador

El repositorio es público, así que **la clave de firma y su contraseña no van aquí**. Se guardan fuera y se pasan al compilar:

```bash
MASDERM_KEYSTORE=/ruta/clave.jks MASDERM_KEYSTORE_PASSWORD=... ./gradlew :app:assembleRelease
```

- Antes de cada entrega, sube `versionCode` en `android/app/build.gradle.kts`.
- Firma siempre con la misma clave. Con otra, Android no deja actualizar: habría que desinstalar y se perderían los datos.
- Una versión nueva se instala encima de la anterior y conserva los datos.

## Diferencias con la de iPhone

- No hay aviso de «versión nueva» dentro de la app: se avisa a mano al enviar cada instalador.
- La cuenta atrás con la pantalla bloqueada es una notificación, no una Live Activity.
- En una tablet el contenido va centrado y se puede girar. En el teléfono, siempre en vertical.
- En los Xiaomi, Redmi y POCO, Perfil explica los dos ajustes del teléfono que hacen falta para que lleguen los avisos.
