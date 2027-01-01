# Masderm RF · App iOS para el RF Face Device Plus

App nativa en SwiftUI que acompaña el uso del RF Face Device Plus de Masderm (modelo JC-F2610).
El aparato no tiene Bluetooth ni registra nada: la app planifica, guía la sesión en tiempo real,
registra lo que el aparato no registra y enseña a usarlo bien.

> App no oficial. No sustituye el consejo médico. Sigue siempre el manual del aparato.

## Cómo abrirla en Xcode

```bash
brew install xcodegen
xcodegen            # genera MasdermRF.xcodeproj a partir de project.yml
open MasdermRF.xcodeproj
```

Requisitos: Xcode 27 o posterior; la app funciona desde iOS 18. Elige un simulador de iPhone y pulsa ⌘R.

Sin Mac: GitHub Actions compila la app en la nube en cada push. Ver [docs/COMPILAR-EN-LA-NUBE.md](docs/COMPILAR-EN-LA-NUBE.md).
Actualizaciones automáticas (contenido por aire, aviso de versión nueva y subida sola a TestFlight): [docs/ACTUALIZACIONES.md](docs/ACTUALIZACIONES.md).

Versión de Android (Kotlin, en `android/`): [docs/ANDROID.md](docs/ANDROID.md).

Tests del núcleo (también funcionan en Linux):

```bash
cd MasdermKit && swift test
```

## Estructura

| Carpeta | Qué contiene |
|---|---|
| `MasdermKit/Sources/DeviceKnowledge` | Las 7 funciones, ficha técnica, límites de seguridad, contraindicaciones y pasos de uso del manual, como datos. |
| `MasdermKit/Sources/PlanEngine` | Motor de reglas puro: plantillas de plan, calendario oficial del manual, validador, recolocar sesiones, pausa por irritación, progresión de nivel y pausas de vacaciones. |
| `MasdermKit/Sources/SessionPlayer` | Temporizador fiel al aparato (4 min, pitido a los 2, minuto de apagado automático) y batería estimada. |
| `MasdermKit/Sources/Reminders` | Qué recordatorios de sesión programar a partir del plan (solo lee el plan). |
| `MasdermKit/Sources/Brand` | BrandConfig (marca blanca) y componentes con el look de masderm.com. |
| `App/Sources` | App SwiftUI + SwiftData: onboarding, Hoy, sesión guiada, Calendario, Progreso, Aprende, Perfil. |
| `Shared` | `SessionActivityAttributes`, el tipo de la Live Activity que comparten la app y la extensión. |
| `Widgets/Sources` | Extensión de widgets: Live Activity del temporizador (pantalla bloqueada y Dynamic Island). |
| `App/Resources/Content` | `brand.json`, `products.json`, `tutorial.json`: lo que Masderm puede cambiar sin tocar código. |
| `preview/` | Vista previa interactiva en HTML para enseñar la app sin Xcode. |

## Plan por hitos

| # | Hito | Estado |
|---|---|---|
| 1 | Esqueleto, BrandTheme, pestañas y DeviceKnowledge con tests | Hecho |
| 2 | Onboarding y cuestionario de contraindicaciones | Hecho (falta Face ID y permisos) |
| 3 | PlanEngine, plantillas y calendario | Hecho |
| 4 | Sesión guiada, notificaciones y Live Activity | Hecho (pendiente de probar en un iPhone real) |
| 5 | Registro postsesión, historial, diario de piel, batería e inventario | Hecho salvo inventario |
| 6 | Tutorial navegable completo | Estructura, vídeos, FAQ y búsqueda hechos; faltan ilustraciones |
| 7 | Fotos de progreso y comparador | Pendiente (modelo de datos listo) |
| 8 | Widgets, App Intents, modo demo y pulido | Pendiente |
| 9 | Apple Watch, modo espejo ARKit, iCloud | Pendiente |

## Garantías de seguridad (cubiertas por tests)

- Ninguna sesión supera 20 min, 8 min con RF, 8 min de EMS/JAW ni 4 min de COOL.
- Nunca dos sesiones completas en días seguidos, como mucho 4 en 7 días y 1 sesión al día.
- Una misma función como máximo 2 veces seguidas.
- Contraindicación marcada: no se planifica ninguna sesión.
- Intervención estética: sesiones bloqueadas 1 mes.
- Un test exhaustivo prueba todas las combinaciones de hasta 5 funciones.

## Sesiones interrumpidas

- El aparato no se comunica con la app: si se apaga, se avisa con «El aparato se ha apagado» y el tiempo se para.
- El progreso se guarda en cada paso (`SessionSnapshot`). «Cerrar» permite seguir más tarde la misma noche,
  terminar ahí (queda como parcial) o borrarla si no se ha usado el aparato.
- Al retomar una función solo corre lo que faltaba, así que nunca se pasan los 8 min de RF ni los 20 de sesión.
- Lo aplicado cuenta para el descanso desde el primer momento. Una sesión parcial registrada cuenta como hecha
  en el calendario y la racha; el historial muestra los minutos reales. Si no se retoma, se registra sola al pasar la noche.
- «Ya la he hecho» apunta una sesión hecha sin el temporizador.

## Antes y ahora, y cierre del plan

- El diario pregunta dos cosas según el plan: su objetivo (firmeza, líneas de expresión, óvalo o contorno de ojos)
  y la luminosidad. Lo pide al empezar y en las semanas 4, 8 y 12 (`SkinJourney`). Iniciación no pregunta.
- Son percepciones: los textos dicen lo que se ha marcado, nunca que se deba al aparato. Sin punto de partida no se compara.
- Al acabar un plan (`PlanClosing`) Hoy propone el siguiente paso, seguir las semanas que falten o hacer una pausa.
- Repetir un plan completado empieza otra vuelta del anillo.

## Notificaciones y Live Activity

- **Recordatorios**: en Perfil › Recordatorios se activan y se elige la hora. Solo avisan los días que el plan
  tiene una sesión pendiente, y se reprograman solos cuando cambia el plan o la app vuelve a primer plano.
  Como mucho 48 pendientes (iOS admite 64 por app).
- **Live Activity**: al pulsar «Empezar» aparece en la pantalla bloqueada y en la Dynamic Island la función,
  el nivel y la cuenta atrás de 4 minutos; al acabar, el minuto que queda antes del apagado automático.
  iOS cuenta los segundos solo, así que sigue bien aunque la app esté en segundo plano.
  Se quita en cuanto la sesión termina en la app.
- **Avisos durante la sesión**: notificaciones locales «urgentes» a los 2 minutos, al acabar cada función
  (con qué botón pulsar) y si el aparato se apaga solo. Con la app abierta solo suenan.
- En el modo demo del tutorial no se crea Live Activity ni se programan avisos.

## Datos pendientes

- Tipografía corporativa exacta (se usa SF Pro).
- Capítulos del vídeo principal por función (`chapters` en `brand.json`, ahora a 0).
- URL de los artículos del centro de ayuda (`helpArticles` en `brand.json`).
- Consumo de producto por sesión, para el inventario.
- Los planes Iniciación, Antiarrugas, Firmeza, Óvalo facial y Contorno de ojos siguen las rutinas
  que propuso Cristina (Marketing), ajustadas a los límites del manual. No son recomendaciones
  oficiales de Masderm.
- La guía de movimientos (`movements` en `tutorial.json`) es la de Cristina. Las fotos
  (`movimiento-*` en Assets) están generadas con IA a partir de una foto del aparato: sustituirlas
  por fotos reales de Masderm si se ofrece la app a la marca.
