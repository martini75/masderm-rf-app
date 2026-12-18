# Actualizaciones automáticas

La app se actualiza sola igual que Ferdinands, con las dos piezas que usa Ferdinands
adaptadas a una app nativa (SwiftUI):

| Ferdinands (Expo) | Masderm RF (SwiftUI) |
|---|---|
| Actualización por aire del JavaScript (expo-updates): se busca al abrir y al volver a la app, con freno de 5 minutos | **Contenido por aire**: el manual (`tutorial.json`), los productos y la marca se descargan al abrir y al volver a la app, con el mismo freno, y se aplican al momento, sin reiniciar |
| Banda «hay una versión nueva» que lleva a TestFlight o al APK (tabla `app_releases`) | **Banda «Hay una versión nueva»** que lleva a TestFlight (`release.json`) |
| `eas build` + `eas submit` a mano | **Cada push a `main` sube sola a TestFlight** |

Apple no deja que una app descargue código nuevo, así que lo que es código (pantallas,
funciones, permisos, icono) solo cambia con una compilación nueva por TestFlight. Lo que es
contenido sí llega por aire, en minutos.

## Cómo fluye

```
push a main que toca la app ──► «Subir a TestFlight» (Mac) ──► Apple la procesa (10-30 min)
                                        │
                                        └─► job «publicar» (Linux): release.json ──► banda en las apps

push a main que solo toca App/Resources/Content ──► «Publicar contenido» (Linux, 1 min)
                                        └─► contenido/*.json + manifest.json ──► las apps lo bajan solas
```

Todo lo que leen las apps está en la rama **`actualizaciones`** del repositorio (la escriben los
workflows; no se edita a mano). La app la lee desde
`https://raw.githubusercontent.com/martini75/masderm-rf-app/actualizaciones` (clave
`MasdermUpdatesFeedURL` en `project.yml`). GitHub sirve esos archivos con hasta 5 minutos de caché.

## Lo que hay que hacer una vez

1. **En el iPhone**: abrir TestFlight › Masderm RF y activar **Actualizaciones automáticas**.
   Así cada compilación nueva se instala sola, sin tocar la banda.
2. **En GitHub**, tras fusionar este cambio: Actions › **Publicar contenido** › Run workflow, para
   crear la rama `actualizaciones` con el contenido actual. A partir de ahí va solo.
3. **Settings › Actions › General › Workflow permissions**: si GitHub no deja escribir al
   workflow, elegir «Read and write permissions» (los workflows ya piden `contents: write`).

## Salvaguardas

- **Nada roto llega a los iPhone.** El workflow valida cada JSON antes de publicarlo, y la app
  comprueba la huella SHA-256 (que llegó entero) y que sabe leerlo con su versión. Si no, se
  queda con el que tenía.
- **El contenido de una compilación nueva manda.** Al instalar otra compilación se tira lo
  descargado, para no enseñar un manual más viejo que el que trae dentro (el falso positivo que
  tuvo Ferdinands el 23 de agosto de 2026).
- **La banda solo sale cuando la compilación ya se puede instalar**: el job «publicar» espera a
  que Apple la marque como procesada. Se puede cerrar y no vuelve hasta la siguiente.
- **Perfil › Versión** dice qué compilación hay instalada y de cuándo es el contenido, y tiene
  «Buscar actualizaciones» para no esperar.

## Coste y límites

- Mientras el repositorio sea **público**, los minutos de Mac de GitHub Actions son gratis.
  Si pasa a **privado**: cada compilación gasta unos 10-15 minutos de Mac (×10 de la cuota
  gratuita de 2.000), y además `raw.githubusercontent.com` deja de servir la rama a las apps.
  En ese caso hay que publicar la rama `actualizaciones` en un sitio público (otro repositorio
  público, GitHub Pages o un servidor) y cambiar `MasdermUpdatesFeedURL`.
- Cambiar solo documentación (`docs/`, `*.md`, `preview/`) no compila.
- La versión visible (`MARKETING_VERSION` en `project.yml`) se sube a mano cuando se quiera;
  el número de compilación sube solo en cada subida.
