# Don Arturo

App de estudio tipo Duolingo para la prueba de acceso a la UNED, con Don Arturo, un basset hound, de mascota.

- `index.html`: la app completa en un solo archivo. Es la misma en el Mac y en el móvil: en pantalla ancha se ve a dos columnas.
- `ios/DonArturo.xcodeproj`: la app de iPhone. Ábrela en Xcode, elige tu iPhone y pulsa ▶︎. Funciona sin conexión.
- `ios/actualizar.sh`: copia `index.html` al proyecto de iPhone. Ejecútalo cuando cambie la app.
- `mascota/`: las 8 poses en PNG transparente.

## Comeback Arc y Stats

Al terminar un bloque, Don Arturo escribe en 📅 Registro diario (Notion):

| Columna | Qué guarda |
|---|---|
| `UNED` | Sesión hecha (3 bloques) |
| `UNED bloques` | Bloques de ese día |
| `UNED total` | Bloques dominados, de 182 |
| `UNED progreso` | Copia del progreso, para que Mac y móvil vayan a la par |

Cada bloque o test guarda además una fila en 📋 UNED · Respuestas, con lo acertado y lo fallado a la primera.

Stats lee las columnas del Registro diario. En el Mac se usa el conector de Notion de Claude; en el iPhone, el token de la integración «Widget iPhone», que se pega una vez y queda en el llavero.

El progreso se guarda también en el dispositivo (clave `curi-uned25-v1`, con el nombre antiguo para no perder lo hecho).
