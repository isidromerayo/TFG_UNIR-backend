#!/bin/bash
# Script para gestionar el backend con Podman Pod
# Uso: ./podman-pod.sh [start|stop|restart|status|logs]

set -e

POD_NAME="backend-pod"
POSTGRES_DB_CONTAINER="postgres_db"
API_SERVICE_CONTAINER="api_service"
POSTGRES_DB_IMAGE="docker.io/isidromerayo/postgres-tfg:1.6.0"
API_SERVICE_IMAGE="docker.io/isidromerayo/spring-backend-tfg:0.7.10"
VOLUME_NAME="tfg_unir-backend_pg_data"

# Cargar variables de entorno desde archivo .env
if [ -f ".env" ]; then
    export $(grep -v '^#' .env | xargs)
fi

# Colores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

function print_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

function print_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

function print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

function check_sql_files() {
    if [ ! -f "../recursos/db/postgresql/01-create.sql" ] || [ ! -f "../recursos/db/postgresql/02-create.sql" ] || [ ! -f "../recursos/db/postgresql/03-create.sql" ]; then
        print_error "Los archivos SQL no existen en ../recursos/db/postgresql/"
        print_error "Asegúrate de que existen los scripts 01, 02 y 03."
        exit 1
    fi
}

function cleanup_containers() {
    # Eliminar contenedores huérfanos con los mismos nombres (pueden quedar de pods anteriores)
    for CONTAINER in $POSTGRES_DB_CONTAINER $API_SERVICE_CONTAINER; do
        if podman container exists $CONTAINER 2>/dev/null; then
            print_warn "Contenedor huérfano '$CONTAINER' encontrado. Eliminándolo..."
            podman rm -f $CONTAINER
        fi
    done

    # Verificar si el pod ya existe
    if podman pod exists $POD_NAME; then
        print_warn "El pod $POD_NAME ya existe. Eliminándolo..."
        podman pod rm -f $POD_NAME
    fi
}

function start_db() {
    print_info "Iniciando solo PostgreSQL (modo desarrollo)..."

    check_sql_files
    cleanup_containers

    # Crear el pod (solo expone 5432, el 8080 lo usará Spring Boot local)
    print_info "Creando pod $POD_NAME..."
    podman pod create --name $POD_NAME -p 5432:5432

    # Ejecutar PostgreSQL
    print_info "Iniciando PostgreSQL..."
    podman run -d --pod $POD_NAME --name $POSTGRES_DB_CONTAINER \
        -v $VOLUME_NAME:/var/lib/postgresql \
        -v $(pwd)/../recursos/db/postgresql/01-create.sql:/docker-entrypoint-initdb.d/01-create.sql \
        -v $(pwd)/../recursos/db/postgresql/02-create.sql:/docker-entrypoint-initdb.d/02-create.sql \
        -v $(pwd)/../recursos/db/postgresql/03-create.sql:/docker-entrypoint-initdb.d/03-create.sql \
        -e POSTGRES_PASSWORD="${POSTGRES_PASSWORD:?define POSTGRES_PASSWORD en .env (cp .env.example .env)}" \
        -e POSTGRES_DB=${POSTGRES_DB:-tfg_unir} \
        -e POSTGRES_USER=${POSTGRES_USER:-user_tfg} \
        $POSTGRES_DB_IMAGE

    # Esperar a que PostgreSQL esté listo
    print_info "Esperando a que PostgreSQL esté listo..."
    RETRIES=30
    until podman exec $POSTGRES_DB_CONTAINER pg_isready -U "${POSTGRES_USER:-user_tfg}" -d "${POSTGRES_DB:-tfg_unir}" &>/dev/null; do
        RETRIES=$((RETRIES - 1))
        if [ $RETRIES -eq 0 ]; then
            print_error "PostgreSQL no respondió tras 30 intentos"
            exit 1
        fi
        sleep 2
    done

    print_info "✅ PostgreSQL listo en localhost:5432"
    print_info "Ahora arranca el backend con:"
    print_info "  ./mvnw spring-boot:run"
}

function start_pod() {
    print_info "Iniciando backend con Podman Pod..."
    
    check_sql_files
    cleanup_containers
    
    # Crear el pod
    print_info "Creando pod $POD_NAME..."
    podman pod create --name $POD_NAME -p 8080:8080 -p 5432:5432
    
    # Ejecutar PostgreSQL
    print_info "Iniciando PostgreSQL..."
    podman run -d --pod $POD_NAME --name $POSTGRES_DB_CONTAINER \
        -v $VOLUME_NAME:/var/lib/postgresql \
        -v $(pwd)/../recursos/db/postgresql/01-create.sql:/docker-entrypoint-initdb.d/01-create.sql \
        -v $(pwd)/../recursos/db/postgresql/02-create.sql:/docker-entrypoint-initdb.d/02-create.sql \
        -v $(pwd)/../recursos/db/postgresql/03-create.sql:/docker-entrypoint-initdb.d/03-create.sql \
        -e POSTGRES_PASSWORD="${POSTGRES_PASSWORD:?define POSTGRES_PASSWORD en .env (cp .env.example .env)}" \
        -e POSTGRES_DB=${POSTGRES_DB:-tfg_unir} \
        -e POSTGRES_USER=${POSTGRES_USER:-user_tfg} \
        $POSTGRES_DB_IMAGE
    
    # Esperar a que PostgreSQL esté listo con pg_isready
    print_info "Esperando a que PostgreSQL esté listo..."
    RETRIES=30
    until podman exec $POSTGRES_DB_CONTAINER pg_isready -U "${POSTGRES_USER:-user_tfg}" -d "${POSTGRES_DB:-tfg_unir}" &>/dev/null; do
        RETRIES=$((RETRIES - 1))
        if [ $RETRIES -eq 0 ]; then
            print_error "PostgreSQL no respondió tras 30 intentos"
            exit 1
        fi
        sleep 2
    done
    print_info "PostgreSQL listo"
    
    # Ejecutar el backend
    print_info "Iniciando backend API..."
    podman run -d --pod $POD_NAME --name $API_SERVICE_CONTAINER \
        -e SPRING_DATASOURCE_URL=jdbc:postgresql://localhost:5432/tfg_unir \
        -e SPRING_DATASOURCE_USERNAME=${SPRING_DATASOURCE_USERNAME:-user_tfg} \
        -e SPRING_DATASOURCE_PASSWORD="${POSTGRES_PASSWORD:?define POSTGRES_PASSWORD en .env (cp .env.example .env)}" \
        -e JWT_SECRET="${JWT_SECRET:?define JWT_SECRET en .env (openssl rand -base64 64)}" \
        $API_SERVICE_IMAGE
    
    print_info "Esperando a que el backend esté listo..."
    sleep 15
    
    print_info "✅ Backend iniciado correctamente"
    print_info "API disponible en: http://localhost:8080/api"
    print_info "Swagger UI en: http://localhost:8080/swagger-ui.html"
}

function stop_pod() {
    print_info "Deteniendo backend..."
    
    if podman pod exists $POD_NAME; then
        podman pod stop $POD_NAME
        podman pod rm $POD_NAME
        print_info "✅ Backend detenido"
    else
        print_warn "El pod $POD_NAME no existe"
    fi
}

function restart_pod() {
    print_info "Reiniciando backend..."
    stop_pod
    start_pod
}

function status_pod() {
    print_info "Estado del backend:"
    echo ""
    
    if podman pod exists $POD_NAME; then
        echo "Pod:"
        podman pod ps --filter name=$POD_NAME
        echo ""
        echo "Contenedores:"
        podman ps --pod --filter pod=$POD_NAME
    else
        print_warn "El pod $POD_NAME no existe"
    fi
}

function logs_pod() {
    if [ -z "$2" ]; then
        print_info "Logs del backend API:"
        podman logs --tail 50 $API_SERVICE_CONTAINER
    else
        case $2 in
            api|backend)
                print_info "Logs del backend API:"
                podman logs --tail 50 $API_SERVICE_CONTAINER
                ;;
            db|postgres)
                print_info "Logs de PostgreSQL:"
                podman logs --tail 50 $POSTGRES_DB_CONTAINER
                ;;
            *)
                print_error "Servicio desconocido: $2"
                print_info "Usa: logs [api|db]"
                exit 1
                ;;
        esac
    fi
}

function show_usage() {
    echo "Uso: $0 [comando]"
    echo ""
    echo "Comandos disponibles:"
    echo "  start      - Iniciar la BD + backend API (imagen Docker)"
    echo "  start-db   - Iniciar solo PostgreSQL (para arrancar Spring Boot local)"
    echo "  stop       - Detener el backend"
    echo "  restart    - Reiniciar el backend"
    echo "  status     - Ver el estado del backend"
    echo "  logs       - Ver logs del backend API"
    echo "  logs api   - Ver logs del backend API"
    echo "  logs db    - Ver logs de PostgreSQL"
    echo ""
    echo "Ejemplos:"
    echo "  $0 start-db          # Solo BD → luego: ./mvnw spring-boot:run"
    echo "  $0 start             # BD + backend imagen Docker"
    echo "  $0 status"
    echo "  $0 logs db"
}

# Main
case ${1:-} in
    start)
        start_pod
        ;;
    start-db)
        start_db
        ;;
    stop)
        stop_pod
        ;;
    restart)
        restart_pod
        ;;
    status)
        status_pod
        ;;
    logs)
        logs_pod "$@"
        ;;
    *)
        show_usage
        exit 1
        ;;
esac
