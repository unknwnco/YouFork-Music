<div align="center">

<img src="assets/branding/youfork-music-readme.svg" alt="Logo de YouFork Music" width="128" />

# YouFork Music

Cliente gratuito de YouTube Music para Android, con reproducción en segundo plano, controlador flotante y letras sincronizadas. Es un fork independiente de [YouPipe Music](https://github.com/SanuSanal/YouPipe-Music).

[![Versión](https://img.shields.io/github/v/release/unknwnco/YouFork-Music?include_prereleases&style=for-the-badge&color=FF0033&label=Versi%C3%B3n)](https://github.com/unknwnco/YouFork-Music/releases)
[![Descargas](https://img.shields.io/github/downloads/unknwnco/YouFork-Music/total?style=for-the-badge&color=212121&label=Descargas)](https://github.com/unknwnco/YouFork-Music/releases)

</div>

## Capturas de pantalla

<table align="center">
  <tr>
    <td align="center"><img src="assets/screenshots/home.webp" width="200" alt="Inicio con recomendaciones y categorías" /><br/><sub><b>Inicio</b></sub></td>
    <td align="center"><img src="assets/screenshots/player.webp" width="200" alt="Reproductor con la portada y controles" /><br/><sub><b>Reproductor</b></sub></td>
    <td align="center"><img src="assets/screenshots/lockscreen.webp" width="200" alt="Reproductor en pantalla de bloqueo" /><br/><sub><b>Pantalla de bloqueo</b></sub></td>
    <td align="center"><img src="assets/screenshots/cast.webp" width="200" alt="Selector de dispositivos para transmitir" /><br/><sub><b>Transmitir</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="assets/screenshots/explore.webp" width="200" alt="Explorar novedades, listas y estados de ánimo" /><br/><sub><b>Explorar</b></sub></td>
    <td align="center"><img src="assets/screenshots/album.webp" width="200" alt="Página de un álbum" /><br/><sub><b>Álbumes</b></sub></td>
    <td align="center"><img src="assets/screenshots/upnext.webp" width="200" alt="Cola de canciones pendientes" /><br/><sub><b>A continuación</b></sub></td>
    <td align="center"><img src="assets/screenshots/video.webp" width="200" alt="Reproductor en modo Video" /><br/><sub><b>Modo Video</b></sub></td>
  </tr>
  <tr>
    <td colspan="2" align="center"><img src="assets/screenshots/bubble.webp" width="200" alt="Controlador flotante de la burbuja sobre Android" /><br/><sub><b>Controlador de burbuja</b></sub></td>
    <td colspan="2" align="center"><img src="assets/screenshots/lyrics.webp" width="200" alt="Letras sincronizadas en el reproductor" /><br/><sub><b>Letras</b></sub></td>
  </tr>
</table>

### En horizontal

<table align="center">
  <tr>
    <td align="center"><a href="assets/screenshots/landscape-player.webp"><img src="assets/screenshots/landscape-player.webp" width="420" alt="Reproductor en horizontal" /></a><br/><sub><b>Reproductor</b></sub></td>
    <td align="center"><a href="assets/screenshots/landscape-video.webp"><img src="assets/screenshots/landscape-video.webp" width="420" alt="Modo Video en horizontal" /></a><br/><sub><b>Modo Video</b></sub></td>
  </tr>
  <tr>
    <td align="center"><a href="assets/screenshots/landscape-upnext.webp"><img src="assets/screenshots/landscape-upnext.webp" width="420" alt="Cola de reproducción en horizontal" /></a><br/><sub><b>A continuación</b></sub></td>
    <td align="center"><a href="assets/screenshots/landscape-lyrics.webp"><img src="assets/screenshots/landscape-lyrics.webp" width="420" alt="Letras sincronizadas en horizontal" /></a><br/><sub><b>Letras</b></sub></td>
  </tr>
</table>

Las capturas de reproducción usan una pista silenciosa, una portada y letras de demostración. La lista de transmisión muestra dispositivos de ejemplo.

## Funciones

### Reproducción

- Explora canciones, álbumes, artistas, playlists, novedades y listas de popularidad.
- Escucha sin anuncios, en segundo plano y con controles en la notificación o en la pantalla de bloqueo.
- Alterna entre **Canción** y **Video** cuando haya una versión compatible. YouFork Music da prioridad al video oficial del artista y puede usar otra versión de la misma canción si el oficial no está disponible.
- Usa la radio continua, la reproducción aleatoria, la repetición y la cola **A continuación**.
- Desliza la portada para pasar a la pista siguiente o volver a la anterior. Desliza hacia arriba desde el tirador para abrir la cola.
- Usa el controlador flotante de la burbuja para cambiar de pista, pausar o continuar fuera de la app. El controlador condensado es el predeterminado y el compacto se puede habilitar en Configuración.
- Ajusta la calidad, la velocidad, el ecualizador, la amplificación y el temporizador de apagado.

### Interfaz y biblioteca

- Tema oscuro con colores extraídos de las portadas. Interfaz en español, inglés o el idioma del dispositivo.
- Letras sincronizadas con [LRCLIB](https://lrclib.net) cuando estén disponibles, con letras de YouTube Music como alternativa.
- Abre la página de cada artista por separado en las canciones con varios créditos, cuando el artista tenga un enlace disponible.
- Descarga canciones para escuchar sin conexión y gestiona tus canciones favoritas, álbumes, listas e historial.
- Inicia sesión de forma opcional para usar la biblioteca y las recomendaciones de tu cuenta. Cambia de canal desde la foto de perfil o desde Configuración.
- Transmite a dispositivos compatibles con Chromecast o DLNA. La aplicación también ofrece integración con Android Auto.

## Descarga

Descarga el APK desde las [releases de YouFork Music](https://github.com/unknwnco/YouFork-Music/releases). La versión 1.0.1 incluye un APK para Android ARM64. Android puede pedirte que autorices la instalación desde el navegador o el gestor de archivos.

Consulta la [guía de publicación](docs/release.md) y la [validación del actualizador](docs/updates.md) para preparar y comprobar APK firmados.

## Privacidad

- YouFork Music no incluye servicios de publicidad, rastreo ni analítica propios.
- La biblioteca local, el historial y las descargas se guardan en el dispositivo. Al iniciar sesión, las funciones de cuenta pueden consultar y sincronizar datos con YouTube Music.
- El inicio de sesión es opcional y se realiza en la página de Google.

## Créditos

- [YouPipe Music](https://github.com/SanuSanal/YouPipe-Music), proyecto de código abierto que sirve de base a YouFork Music.
- [NewPipeExtractor](https://github.com/TeamNewPipe/NewPipeExtractor), obtención de formatos de audio.
- [just_audio](https://pub.dev/packages/just_audio) y [audio_service](https://pub.dev/packages/audio_service), reproducción y controles multimedia.
- [LRCLIB](https://lrclib.net), letras sincronizadas.
- [SponsorBlock](https://sponsor.ajay.app), saltos de segmentos.
- [drift](https://pub.dev/packages/drift), base de datos de la biblioteca local.

Si quieres apoyar al autor de YouPipe Music, puedes hacerlo por [Buy Me a Coffee](https://www.buymeacoffee.com/sanalm555k), [PayPal](https://www.paypal.com/donate/?hosted_button_id=HBGNBZL5VRMTY) o [Revolut](https://revolut.me/sanalmyfyj).

<details>
<summary><b>Para desarrolladores</b></summary>

La navegación, la búsqueda y las funciones de cuenta usan un cliente Dart para InnerTube. NewPipeExtractor resuelve los formatos de reproducción en Android, `just_audio` reproduce el audio y `audio_service` gestiona la sesión multimedia. La biblioteca usa SQLite con `drift`.

Consulta la [documentación de arquitectura](docs/architecture.md) y [AGENTS.md](AGENTS.md) antes de contribuir.

```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter test
flutter test --tags live --run-skipped
flutter run
```

</details>

## 📄 Licencia

YouPipe Music se distribuye bajo la [Licencia Pública General de GNU v3.0](https://github.com/SanuSanal/YouPipe-Music/blob/main/LICENSE). Puedes usar, modificar y compartir el código. Si distribuyes una aplicación creada a partir de él, esa aplicación también debe ser compatible con la GPL y su código fuente debe estar disponible.

---

## ⚖️ Aviso legal

1. YouFork Music es una aplicación no oficial. No está afiliada a YouTube, Google LLC ni a sus filiales, ni cuenta con su respaldo.
2. Las marcas, la música y el contenido que se muestran o reproducen pertenecen a sus respectivos titulares.
3. La aplicación usa interfaces internas de YouTube Music. Está destinada al uso personal y se distribuye fuera de Play Store.
4. Úsala bajo tu propia responsabilidad. El desarrollador no se hace responsable del uso indebido ni de los problemas derivados del uso.

<div align="center">
<sub>Made with ♥ for music lovers</sub>
</div>
