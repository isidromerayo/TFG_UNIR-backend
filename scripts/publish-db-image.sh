#!/bin/bash

# Script para construir y publicar la imagen de PostgreSQL en Docker Hub
# Uso: ./publish-db-image.sh <version> [--dry-run] [--skip-login]
#
# La versión es obligatoria y sigue SemVer X.Y.Z (no hay valor por defecto):
#   MAJOR: cambios incompatibles (contrato de datos/volumen, migración mayor).
#   MINOR: cambios en datos/seed (db/postgresql/**) o de versión de PostgreSQL.
#   PATCH: reconstrucción de seguridad con los mismos datos y versión de PostgreSQL.
# Reglas completas: AGENTS.md (Release Flow) y docs/docker/DOCKER_IMAGES_GUIDE.md.
#
# Ejemplos:
#   ./publish-db-image.sh 1.6.0        # versión SemVer obligatoria
#   ./publish-db-image.sh --dry-run    # solo mostrar qué haría (requiere versión)
#
# NOTA: POSTGRES_PASSWORD NO se embebe en la imagen (evita exposición en
# docker history). Se pasa en runtime via docker-compose.yml o podman-pod.sh.

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

DOCKER_USER="isidromerayo"
DB_VERSION=""
DRY_RUN=false
SKIP_LOGIN=false

# --- Funciones de output ---
print_step()   { echo -e "${YELLOW}>>> $1${NC}"; }
print_success(){ echo -e "${GREEN}✓ $1${NC}"; }
print_error()  { echo -e "${RED}✗ $1${NC}"; }
print_info()   { echo -e "${BLUE}ℹ $1${NC}"; }

# --- Procesar argumentos ---
for arg in "$@"; do
  case "$arg" in
    --dry-run)
      DRY_RUN=true
      ;;
    --skip-login)
      SKIP_LOGIN=true
      ;;
    --password)
      print_error "--password no está soportado. Las credenciales se pasan en runtime."
      exit 1
      ;;
    --*)
      print_error "Argumento desconocido: $arg"
      echo "Uso: $0 <version> [--dry-run] [--skip-login]"
      exit 1
      ;;
    *)
      DB_VERSION="$arg"
      ;;
  esac
done

if [ -z "$DB_VERSION" ]; then
    print_error "La versión es obligatoria (formato SemVer X.Y.Z, p. ej. 1.6.0)"
    echo "Uso: $0 <version> [--dry-run] [--skip-login]"
    exit 1
fi
if ! echo "$DB_VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$'; then
    print_error "Versión inválida: '${DB_VERSION}' (formato esperado X.Y.Z)"
    exit 1
fi

# Los valores de DB y USER no son secretos: se pueden leer del entorno
# o usar los valores por defecto del Dockerfile.
DB_NAME="${POSTGRES_DB:-tfg_unir}"
DB_USER="${POSTGRES_USER:-user_tfg}"

DOCKERFILE="Dockerfile-db-postgresql"
IMAGE_NAME="${DOCKER_USER}/postgres-tfg"

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}Publicar imagen de PostgreSQL en Docker Hub${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

if [ ! -f "$DOCKERFILE" ]; then
    print_error "Archivo ${DOCKERFILE} no encontrado"
    print_error "Ejecuta este script desde TFG_UNIR-backend/"
    exit 1
fi

print_info "Versión: ${DB_VERSION}"
print_info "POSTGRES_PASSWORD se pasa en runtime (no embebida en la imagen)"
echo ""

if [ "$DRY_RUN" = true ]; then
    print_info "Modo DRY RUN — no se ejecutará ninguna acción real"
    echo ""
fi

# --- Detectar Docker o Podman ---
if command -v docker &> /dev/null && docker info &> /dev/null; then
    CONTAINER_CMD="docker"
elif command -v podman &> /dev/null; then
    CONTAINER_CMD="podman"
else
    print_error "Ni Docker ni Podman están disponibles"
    exit 1
fi
print_info "Usando: $CONTAINER_CMD"
echo ""

# --- Construir ---
# POSTGRES_PASSWORD no se pasa como --build-arg: ya no es ARG en el Dockerfile.
# POSTGRES_DB y POSTGRES_USER sí son ARGs seguros (no son secretos).
print_step "Construyendo imagen PostgreSQL v${DB_VERSION}..."
BUILD_ARGS="--build-arg POSTGRES_DB=${DB_NAME} --build-arg POSTGRES_USER=${DB_USER}"
TAGS="-t ${IMAGE_NAME}:${DB_VERSION} -t ${IMAGE_NAME}:latest"
if [ "$DRY_RUN" = true ]; then
    print_info "  $CONTAINER_CMD build -f $DOCKERFILE $BUILD_ARGS $TAGS ."
else
    $CONTAINER_CMD build -f $DOCKERFILE $BUILD_ARGS $TAGS .
    print_success "Imagen PostgreSQL construida"
fi

# --- Login ---
if [ "$SKIP_LOGIN" = false ] && [ "$DRY_RUN" = false ]; then
    print_step "Verificando autenticación en Docker Hub..."
    if ! $CONTAINER_CMD login docker.io --get-login &>/dev/null; then
        print_info "Necesitas autenticarte en Docker Hub"
        $CONTAINER_CMD login docker.io
        if [ $? -ne 0 ]; then
            print_error "Autenticación fallida"
            exit 1
        fi
    fi
    print_success "Autenticado en Docker Hub"
fi

# --- Publicar ---
print_step "Publicando PostgreSQL v${DB_VERSION}..."
if [ "$DRY_RUN" = true ]; then
    print_info "  $CONTAINER_CMD push ${IMAGE_NAME}:${DB_VERSION}"
    print_info "  $CONTAINER_CMD push ${IMAGE_NAME}:latest"
else
    $CONTAINER_CMD push ${IMAGE_NAME}:${DB_VERSION}
    $CONTAINER_CMD push ${IMAGE_NAME}:latest
    print_success "PostgreSQL publicado"
fi

# --- Resumen ---
echo ""
echo -e "${BLUE}========================================${NC}"
if [ "$DRY_RUN" = true ]; then
    echo -e "${YELLOW}⚠  DRY RUN — NADA SE PUBLICÓ${NC}"
else
    echo -e "${GREEN}✓ IMAGEN PUBLICADA EXITOSAMENTE${NC}"
fi
echo -e "${BLUE}========================================${NC}"
echo ""
echo "Imagen:"
echo "   ${IMAGE_NAME}:${DB_VERSION}"
echo "   ${IMAGE_NAME}:latest"
echo ""
echo "Recuerda pasar POSTGRES_PASSWORD en runtime:"
echo "  docker compose up -d   (usa .env o variable de entorno)"
echo "  ./scripts/podman-pod.sh start"
echo ""
