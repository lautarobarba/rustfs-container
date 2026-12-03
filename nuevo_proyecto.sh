#!/usr/bin/env bash
# Da de alta un proyecto en RustFS: bucket privado + usuario propio + política limitada a ese bucket.
#
#   sudo ./nuevo_proyecto.sh <proyecto> [entorno]      # entorno por defecto: prod
#   sudo ./nuevo_proyecto.sh centinela                 # -> bucket centinela-prod, usuario centinela-prod
#
# Las credenciales de la app NO se muestran: quedan en credenciales/<bucket>.env (600, solo root)
# listas para copiar al .env del proyecto. Ver PROYECTOS.md.
set -euo pipefail

PROYECTO=${1:?uso: $0 <proyecto> [entorno]}
ENTORNO=${2:-prod}
BUCKET="${PROYECTO}-${ENTORNO}"
POLICY="${BUCKET}-rw"
RC_IMG=rustfs/rc:v0.1.38
ENDPOINT_LAN=${ENDPOINT_LAN:-http://192.168.0.21:9002}

[[ "$BUCKET" =~ ^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$ ]] || { echo "Nombre inválido: '$BUCKET' (minúsculas, números y guiones, 3-63)" >&2; exit 2; }
[ "$(id -u)" = 0 ] || { echo "Ejecutar con sudo/root" >&2; exit 1; }

WORKDIR=$(dirname "$(realpath "$0")")
cd "$WORKDIR"
set -a; . ./.env; set +a
NET=$(docker inspect --format '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{end}}' rustfs)
CRED_DIR=${WORKDIR}/credenciales
CRED_FILE=${CRED_DIR}/${BUCKET}.env
[ -e "$CRED_FILE" ] && { echo "Ya existe $CRED_FILE: el proyecto ya fue dado de alta" >&2; exit 3; }

APP_KEY=${BUCKET}
APP_SECRET=$(od -An -N30 -tx1 /dev/urandom | tr -d ' \n')   # 60 hex (sin tr|head: rompe con pipefail)
TMP=$(mktemp -d); chmod 755 "$TMP"; trap 'rm -rf "$TMP"' EXIT

cat >"$TMP/policy.json" <<EOF
{"Version":"2012-10-17","Statement":[
 {"Effect":"Allow","Action":["s3:ListBucket","s3:GetBucketLocation","s3:ListBucketMultipartUploads","s3:ListBucketVersions"],"Resource":["arn:aws:s3:::${BUCKET}"]},
 {"Effect":"Allow","Action":["s3:GetObject","s3:GetObjectVersion","s3:PutObject","s3:DeleteObject","s3:AbortMultipartUpload","s3:ListMultipartUploadParts"],"Resource":["arn:aws:s3:::${BUCKET}/*"]}]}
EOF

rc() { docker run --rm --network "$NET" -e "RC_HOST_r=http://${RUSTFS_ACCESS_KEY}:${RUSTFS_SECRET_KEY}@rustfs:9000" -v "$TMP:/w:ro" "$RC_IMG" "$@" </dev/null; }

echo ">> Bucket ${BUCKET}";            rc bucket create "r/${BUCKET}" >/dev/null
echo ">> Versionado";                  rc bucket version enable "r/${BUCKET}" >/dev/null
echo ">> Política ${POLICY}";          rc admin policy create r "${POLICY}" /w/policy.json >/dev/null
echo ">> Usuario ${APP_KEY}";          rc admin user add r "${APP_KEY}" "${APP_SECRET}" >/dev/null
echo ">> Asignar política";            rc admin policy attach r "${POLICY}" --user "${APP_KEY}" >/dev/null

install -d -m 700 "$CRED_DIR"
umask 077
cat >"$CRED_FILE" <<EOF
# RustFS - ${BUCKET} (generado $(date -Iseconds)). Copiar al .env del proyecto.
S3_ENDPOINT=${ENDPOINT_LAN}
S3_REGION=us-east-1
S3_BUCKET=${BUCKET}
S3_ACCESS_KEY=${APP_KEY}
S3_SECRET_KEY=${APP_SECRET}
S3_FORCE_PATH_STYLE=true
EOF
echo ">> OK. Credenciales en ${CRED_FILE} (600, solo root)"
