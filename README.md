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

Requisitos: Xcode 16 o posterior, iOS 18. Elige un simulador de iPhone y pulsa ⌘R.

Sin Mac: GitHub Actions compila la app en la nube en cada push. Ver [docs/COMPILAR-EN-LA-NUBE.md](docs/COMPILAR-EN-LA-NUBE.md).
Actualizaciones automáticas (contenido por aire, aviso de versión nueva y subida sola a TestFlight): [docs/ACTUALIZACIONES.md](docs/ACTUALIZACIONES.md).

Tests del núcleo (también funcionan en Linux):

```bash
cd MasdermKit && swift test
```

## Estructura

| Carpeta | Qué contiene |
|---|---|
| `MasdermKit/Sources/DeviceKnowledge` | Las 7 funciones, ficha técnica, límites de seguridad, contraindicaciones y pasos de uso del manual, como datos. |
| `MasdermKit/Sources/PlanEngine` | Motor de reglas puro: plantillas de plan, calendario oficial (borrador), validador, recolocar sesiones, pausa por irritación, progresión de nivel y pausas de vacaciones. |
| `MasdermKit/Sources/SessionPlayer` | Temporizador fiel al aparato (4 min, pitido a los 2, minuto de apagado automático) y batería estimada. |
| `MasdermKit/Sources/Brand` | BrandConfig (marca blanca) y componentes con el look de masderm.com. |
| `App/Sources` | App SwiftUI + SwiftData: onboarding, Hoy, sesión guiada, Calendario, Progreso, Aprende, Perfil. |
| `App/Resources/Content` | `brand.json`, `products.json`, `tutorial.json`: lo que Masderm puede cambiar sin tocar código. |
| `preview/` | Vista previa interactiva en HTML para enseñar la app sin Xcode. |

## Plan por hitos

| # | Hito | Estado |
|---|---|---|
| 1 | Esqueleto, BrandTheme, pestañas y DeviceKnowledge con tests | Hecho |
| 2 | Onboarding y cuestionario de contraindicaciones | Hecho (falta Face ID y permisos) |
| 3 | PlanEngine, plantillas y calendario | Hecho (calendario oficial en borrador) |
| 4 | Sesión guiada, notificaciones y Live Activity | Temporizador y pantalla hechos; faltan notificaciones y Live Activity |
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

## Datos pendientes

- Qué día toca la Sesión A, la B o solo COOL en el calendario de 4 semanas del manual.
  Se cambia en `OfficialCalendar.draft` (`PlanTemplates.swift`); hasta entonces el plan se marca como borrador.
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
