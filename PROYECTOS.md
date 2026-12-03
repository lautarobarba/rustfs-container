# Archivos multimedia de los proyectos en RustFS

Convención para guardar imágenes, videos, PDFs, etc. de cada sistema en RustFS, de forma que cada
sistema se pueda respaldar, restaurar o migrar en **3 partes independientes**:

| Parte | Qué es | Dónde vive |
| --- | --- | --- |
| 1. Base de datos | dump `.sql.gz` | `mysql-database-container` / `postgres-database-container` |
| 2. Archivos | `<bucket>-AAAAMMDD-HHMM.tar.gz` | este proyecto (RustFS) |
| 3. Configuración | `.env` del proyecto (incluye las credenciales S3) | repo del proyecto |

## Reglas

1. **Un bucket por proyecto y entorno**: `<proyecto>-<entorno>` (ej. `centinela-prod`, `tattoo-dev`).
   Minúsculas, números y guiones.
2. **Un usuario de RustFS por bucket**, con una política que sólo permite operar sobre su bucket.
   La credencial root del `.env` de RustFS es sólo para administrar: **nunca** va en una app.
3. **Buckets privados**. Las apps entregan archivos con **URLs prefirmadas** (expiración corta).
   Si un proyecto necesita archivos públicos (ej. avatares), crear un bucket aparte `<proyecto>-<entorno>-public`
   con lectura anónima, sin mezclar con los privados.
4. **Dentro del bucket se organiza con prefijos** ("carpetas"), por ejemplo:
   `images/`, `videos/`, `docs/`, o por entidad: `users/<id>/avatar.jpg`, `orders/<id>/factura.pdf`.
   En la base de datos se guarda **la key** (`users/42/avatar.jpg`), nunca la URL completa: así el
   endpoint/dominio puede cambiar sin migrar datos.
5. **Versionado activado** en cada bucket (recupera archivos pisados o borrados por error).

## Alta de un proyecto

```bash
sudo ./nuevo_proyecto.sh <proyecto> [entorno]     # entorno por defecto: prod
sudo cat credenciales/<proyecto>-<entorno>.env      # copiar al .env del proyecto
```

Crea el bucket, activa el versionado, crea el usuario y la política `<bucket>-rw` y deja las
credenciales en `credenciales/<bucket>.env` (permisos 600, ignorado por git).

## Configuración de la app

| Variable | Valor |
| --- | --- |
| `S3_ENDPOINT` | `http://192.168.0.21:9002` (LAN) |
| `S3_REGION` | `us-east-1` (cualquiera) |
| `S3_BUCKET` | `<proyecto>-<entorno>` |
| `S3_ACCESS_KEY` / `S3_SECRET_KEY` | las del archivo de credenciales |
| Path style | **habilitado** (`forcePathStyle: true` / `use_path_style_endpoint`) |

> Las URLs prefirmadas se firman con el host del endpoint: **generarlas con el mismo endpoint que
> va a usar quien descarga**. Si el navegador accede por otro host/dominio, la firma no coincide
> (`SignatureDoesNotMatch`). Hoy el endpoint es sólo LAN; para descargas desde internet hará falta
> un dominio público (ej. `s3.desarrollosur.com.ar` por SafeLine → NPM) y firmar con ese dominio.

## Baja de un proyecto

Desde la consola web o con `rc` (root): vaciar y borrar el bucket, borrar el usuario y la política
`<bucket>-rw`, y borrar `credenciales/<bucket>.env`. Hacer antes un backup del bucket.
