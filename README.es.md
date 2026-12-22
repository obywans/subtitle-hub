# SubtitleHub

> **Libre y gratuito. Nadie tiene que registrarse en ningún sitio ni pagar por un servicio gratuito. Sin publicidad. No buscamos mérito ni nombre: cada fuente conserva el suyo.**

Versión actual: 0.13.7 (ver [CHANGELOG.md](CHANGELOG.md)). Aplicación web: https://obywans.github.io/subtitle-hub/

Herramientas gratuitas para subtítulos. Traduce, edita y convierte archivos de subtítulos en tu navegador. Tus archivos se quedan en tu dispositivo.

## En palabras sencillas

<p align="center"><img src="docs/img/web-app.png" alt="Aplicación web de SubtitleHub: añade un archivo de subtítulos, elige un idioma y empieza" width="100%"></p>

**Qué hace:** Subtítulos para películas y series. Abre la página web, añade un archivo de subtítulos y tradúcelo, corrígelo o cambia su formato. Un complemento para VLC busca subtítulos para la película que ves.

**Para quién:** Cualquier persona que ve películas o series con subtítulos.

**¿Puedo usarlo?** Sí. Abre la página web. No necesitas cuenta y no pagas nada. Tus archivos se quedan en tu dispositivo.

¿No conoces estas palabras? Hay un glosario corto (repositorio, código abierto, plugin, Docker y más) en https://obywans.github.io/

## Qué incluye

- **Aplicación web** (GitHub Pages, sin servidor): arrastra varios archivos, convierte entre SRT, VTT, ASS, SSA, SUB (MicroDVD) y SBV, traduce temporadas completas, descarga por separado o en ZIP, edita con deshacer y rehacer, busca y reemplaza, desplaza y re-sincroniza, divide y une, revisa solapamientos y previsualiza sobre un vídeo local.
- **Traducción en tu dispositivo:** Bergamot (el motor de Firefox Translations) corre en WebAssembly. Sin clave de API. Sin coste. Solo se descargan los archivos del modelo, una vez.
- **Extensión de VLC (VLC 3):** funciona como VLSub OpenSubtitles.com, con varias fuentes en una sola lista (OpenSubtitles.com, Gestdown, YTS-Subs, The Subtitle DB). Busca por hash o por nombre, descarga y carga los subtítulos dentro de VLC. Un botón abre la aplicación web para traducir en tu dispositivo. Ver [docs/SOURCES.md](docs/SOURCES.md).
- **Idiomas de la interfaz:** inglés, español y rumano (extensión de VLC y aplicación web).

## Gratis: qué significa aquí

- El software y el alojamiento cuestan 0.
- La traducción local cubre 11 idiomas. Los demás pares pasan por inglés. La calidad es menor que la de los modelos grandes en línea.
- MyMemory es opcional, tiene cuota diaria y envía tu texto fuera. Está apagado hasta que aceptes.
- La búsqueda en OpenSubtitles necesita tu propia clave gratuita. El servicio fija cuotas y condiciones.

## Instalar la extensión de VLC

Windows (PowerShell):

```powershell
irm https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.ps1 | iex
```

macOS y Linux (Terminal):

```bash
curl -fsSL https://raw.githubusercontent.com/obywans/subtitle-hub/main/scripts/install.sh | sh
```

El script cierra VLC si está abierto, instala la extensión y vuelve a abrirlo. En macOS: menú VLC, Extensiones. En Windows y Linux: Ver, SubtitleHub. Detalles (en inglés): [docs/vlc.md](docs/vlc.md).

## Dedicatoria

La cuenta que publica este proyecto se llama `obywans`, en honor al maestro Obi-Wan Kenobi. *Hello there!*

SubtitleHub es un homenaje de aficionado y no tiene relación con Lucasfilm ni con Disney. Star Wars y los nombres de sus personajes pertenecen a sus dueños. El proyecto no usa ninguna imagen ni logotipo de Star Wars.

## Desarrollo

```bash
npm install
npm run dev
npm test
npm run test:lua
npm run build
```

Más detalles en [README.md](README.md) y en la carpeta [docs](docs).

## Contacto

obywans@gmail.com
