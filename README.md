# Don Ricardo

App de estudio tipo Duolingo para la prueba de acceso a la UNED, con Don Ricardo, un basset hound, de mascota.

- `index.html`: la app completa en un solo archivo. Es la misma en el Mac y en el móvil: en pantalla ancha se ve a dos columnas.
- `mac/instalar.sh`: compila la app de Mac y la instala en `~/Applications`. Se ejecuta una vez.
- `ios/DonRicardo.xcodeproj`: la app de iPhone. Ábrela en Xcode, elige tu iPhone y pulsa ▶︎. Funciona sin conexión.
- `ios/actualizar.sh`: copia `index.html` al proyecto de iPhone. Ejecútalo cuando cambie la app.
- `mascota/`: las 8 poses en PNG transparente.
- `conocimiento/`: referencias para diseñar la app, como el [método de estudio](conocimiento/metodo-estudio.md). La app no las lee.

## Mac

```
sh mac/instalar.sh
```

La app lee `index.html` de esta carpeta. Después de un `git pull` se actualiza sola, también si está abierta (si estás en un bloque, espera a que vuelvas al inicio). Si el pull cambia algo de `mac/`, un hook la recompila. Si mueves la carpeta, ejecuta otra vez el instalador.

## Comeback Arc y Stats

Al terminar un bloque, Don Ricardo escribe en 📅 Registro diario (Notion):

| Columna | Qué guarda |
|---|---|
| `UNED` | Sesión hecha (3 bloques) |
| `UNED bloques` | Bloques de ese día |
| `UNED total` | Bloques dominados, de 182 |
| `UNED progreso` | Copia del progreso, para que Mac y móvil vayan a la par |

Cada bloque o test guarda además una fila en 📋 UNED · Respuestas, con lo acertado y lo fallado a la primera.

Stats lee las columnas del Registro diario. En la versión web se usa el conector de Notion de Claude; en el iPhone y en la app de Mac, el token de la integración «Widget iPhone», que se pega una vez en cada uno y queda en el llavero.

El progreso se guarda también en el dispositivo (clave `curi-uned25-v1`, con el nombre antiguo para no perder lo hecho). Por lo mismo siguen con el nombre anterior los identificadores internos `com.aaronespinosa.donarturo`, `arturo://` y `donarturo://`: no se ven, y cambiarlos borraría el progreso y el token guardados.
