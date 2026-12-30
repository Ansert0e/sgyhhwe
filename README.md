# Watchlist — iOS

Aplicación nativa SwiftUI para llevar el seguimiento de series y episodios. Proyecto base para Xcode, iOS 17 o posterior.

## Funciones incluidas

- Biblioteca local de series con portadas y progreso.
- Búsqueda e importación de series, sinopsis, temporadas y episodios desde TMDB.
- Marcar episodios como vistos o guardar el minuto/segundo donde se pausaron.
- Vista de continuar viendo y estadísticas básicas.
- App Intent para consultar por Siri el siguiente episodio pendiente y la última posición guardada.
- Datos de Watchlist almacenados localmente con SwiftData. La clave de TMDB queda configurada para uso personal y se guarda en UserDefaults del dispositivo.

## Abrir y ejecutar

1. Abre `Watchlist.xcodeproj` con Xcode 15 o posterior (recomendado Xcode 16+).
2. Selecciona el target **Watchlist** y un simulador o iPhone conectado.
3. En **Signing & Capabilities**, selecciona tu Team de desarrollo. Cambia `com.andres.watchlist` si quieres usar otro Bundle Identifier.
4. Compila y ejecuta.
5. Introduce tu clave API de TMDB en Ajustes para habilitar la búsqueda e importación.
6. En la app Atajos/Siri, busca la acción **Consultar progreso de una serie** o usa las frases sugeridas por Watchlist. Siri puede pedir el nombre de la serie.

## Notas importantes

- La clave API de TMDB se configura desde Ajustes y se guarda localmente en el dispositivo. No publiques claves personales ni credenciales.
- La importación trae las temporadas publicadas que aparecen en TMDB. Puede tardar en series con muchas temporadas porque consulta cada temporada.
- La integración Siri está implementada con App Intents. La experiencia de lenguaje natural avanzada depende de la versión de iOS, el idioma, el dispositivo y las funciones de Apple Intelligence disponibles. La acción también puede ejecutarse desde Atajos.
- El proyecto requiere compilación y firma con Xcode y una cuenta Apple para instalarlo en un iPhone. Este paquete es el proyecto fuente, no un IPA ya firmado.
- Los pósteres y metadatos proceden de TMDB. Consulta sus condiciones de uso y atribución antes de distribuir públicamente la app.


## Obtener un IPA sin firmar desde GitHub Actions

Este repositorio incluye `.github/workflows/build.yml`. Sube el proyecto a un repositorio de GitHub, abre la pestaña **Actions**, selecciona **Build unsigned iOS IPA** y pulsa **Run workflow**. GitHub compilará en un runner macOS con Xcode y publicará `Watchlist-unsigned.ipa` como artifact del job. Descárgalo y fírmalo con tu herramienta habitual.

La compilación remota requiere que el proyecto esté en un repositorio de GitHub y que GitHub Actions esté habilitado. Este entorno de generación no incluye macOS/Xcode, por lo que no puede producir ni verificar aquí el binario IPA.


## Catálogo de proveedores y reproducción

La aplicación incluye una pantalla **Explorar proveedores** accesible desde Inicio. Permite cargar catálogos de conexiones guardadas en Ajustes:

- **Xtream Codes:** canales en vivo, películas y series; las series pueden abrir su lista de episodios cuando el servidor ofrece `get_series_info`.
- **M3U:** importa entradas `#EXTINF` con URL de stream; los elementos se clasifican como canales o películas según el grupo y la extensión disponibles en la lista.
- **Reproductor:** reproducción integrada con AVPlayer, controles nativos, selección de pistas de audio y subtítulos cuando el stream las expone, y guardado local de la última posición.

La calidad se deja en modo automático para streams HLS. AVPlayer no expone un selector manual universal de bitrate para todas las fuentes; la disponibilidad de idiomas, subtítulos, resoluciones y formatos depende del proveedor. M3U no tiene un estándar universal para representar temporadas y episodios, por lo que la navegación de series se ofrece con el catálogo Xtream.

Las conexiones se guardan en el llavero de iOS. Utiliza únicamente listas y servicios a los que tengas autorización de acceso.
