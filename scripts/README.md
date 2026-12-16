# Scripts del Backend

Scripts de utilidad para el backend TFG UNIR.

## Scripts Disponibles

### 🐳 Publicación de Imágenes Docker

#### `publish-images.sh`
Script para construir y publicar la imagen del backend en Docker Hub. Solo publica versiones que **no** sean SNAPSHOT.

**Uso:**
```bash
# Publicar con versión extraída del pom.xml
./scripts/publish-images.sh

# Solo mostrar qué haría (sin ejecutar)
./scripts/publish-images.sh --dry-run

# Especificar versión manualmente
./scripts/publish-images.sh --version 0.7.10

# Omitir login en Docker Hub
./scripts/publish-images.sh --skip-login

# Publicar una imagen ya construida y escaneada (sin rebuild)
./scripts/publish-images.sh --skip-login --skip-build
```

**Flags:**
| Flag | Descripción |
|------|-------------|
| `--version X.Y.Z` | Sobrescribe la versión detectada del pom.xml |
| `--dry-run` | Muestra los comandos sin ejecutarlos |
| `--skip-login` | Omite la verificación de login en Docker Hub |
| `--skip-build` | Reutiliza la imagen ya construida con los tags finales (falla si no existe); lo usa `release.yml` para publicar exactamente la imagen escaneada por Grype |

**Qué hace:**
1. Extrae la versión del `pom.xml` (valida formato semver)
2. Rechaza versiones SNAPSHOT
3. Construye la imagen del backend con `--build-arg VERSION`
4. Etiqueta con `:version` y `:latest`
5. Publica en Docker Hub

**Requisitos:**
- Backend compilado (`./mvnw clean package`)
- Autenticado en Docker Hub (`docker login` o `podman login`)

#### `publish-db-image.sh`
Script para construir y publicar la imagen de PostgreSQL en Docker Hub.

**Uso:** la versión es obligatoria y sigue SemVer estricto `X.Y.Z` (no hay valor por defecto):
`MAJOR` = cambio incompatible; `MINOR` = datos/seed (`db/postgresql/**`) o versión de PostgreSQL;
`PATCH` = reconstrucción de seguridad con los mismos datos y versión de PostgreSQL. Los tags son
inmutables (no se reutiliza/sobrescribe una etiqueta publicada). Reglas completas en `AGENTS.md`
(Release Flow) y `docs/docker/DOCKER_IMAGES_GUIDE.md`.

```bash
# Versión específica (obligatoria, SemVer X.Y.Z)
./scripts/publish-db-image.sh 1.4.1

# Solo mostrar qué haría (también requiere versión)
./scripts/publish-db-image.sh 1.4.1 --dry-run
```

**Variables de entorno opcionales:**
| Variable | Descripción | Default |
|----------|-------------|---------|
| `POSTGRES_DB` | Nombre de la base de datos | `tfg_unir` |
| `POSTGRES_USER` | Usuario de PostgreSQL | `user_tfg` |

> **Seguridad**: `POSTGRES_PASSWORD` **no** se embebe en la imagen para evitar que quede expuesta en el historial de capas (`docker history`). Se pasa en runtime vía `docker-compose.yml` o `podman-pod.sh`.

**Qué hace:**
1. Construye la imagen de PostgreSQL con `POSTGRES_DB` y `POSTGRES_USER` como `--build-arg`
2. Etiqueta con `:version` y `:latest`
3. Publica en Docker Hub

#### `build-and-test-bcrypt.sh` *(DEPRECATED - legacy MariaDB)*
Script legacy que verificaba BCrypt en MariaDB. Ya no es funcional tras la migración a PostgreSQL.

**Uso:** No usar — se mantiene solo como referencia histórica.

#### `test-login.sh`
Script simple para probar el login con diferentes usuarios.

**Uso:**
```bash
# Probar todos los usuarios de prueba
./scripts/test-login.sh

# Probar un usuario específico
./scripts/test-login.sh maria@localhost 1234
```

**Usuarios de prueba:**
- maria@localhost / 1234
- helena@localhost / 1234
- carlos@localhost / 1234
- ines@localhost / 1234
- Alva_Streich@example.net / TFG_1234

### 🐳 Contenedores

#### `podman-pod.sh`
Script para gestionar contenedores con Podman Pod (alternativa a docker-compose).

⚠️ **IMPORTANTE**: Si usas Podman, usa este script en lugar de `podman-compose` debido a problemas de DNS.

⚠️ **Variables obligatorias**: `POSTGRES_PASSWORD` y `JWT_SECRET` deben estar definidas en `.env`
(el script lo carga solo); si faltan, aborta con un mensaje. No hay valores por defecto.
`JWT_SECRET` se genera con `openssl rand -base64 64`.

**Uso:**
```bash
# Iniciar pod
./scripts/podman-pod.sh start

# Detener pod
./scripts/podman-pod.sh stop

# Reiniciar pod
./scripts/podman-pod.sh restart

# Ver estado
./scripts/podman-pod.sh status

# Ver logs del backend
./scripts/podman-pod.sh logs
./scripts/podman-pod.sh logs api

# Ver logs de PostgreSQL
./scripts/podman-pod.sh logs db
```

**Ventajas sobre podman-compose:**
- ✅ Mejor resolución DNS entre contenedores (usan localhost)
- ✅ Más estable en sistemas Linux
- ✅ Similar a Pods de Kubernetes
- ✅ No requiere daemon

**Documentación completa**: Ver [docs/PODMAN_GUIDE.md](../docs/PODMAN_GUIDE.md)

## Estructura de Directorios

```
scripts/
├── README.md                    # Este archivo
├── publish-images.sh            # Publicar imagen del backend
├── publish-db-image.sh          # Publicar imagen de PostgreSQL
├── build-and-test-bcrypt.sh     # Build y test BCrypt
├── test-login.sh                # Pruebas de login
└── podman-pod.sh                # Gestión Podman Pod
```

## Quick Start

### Publicar imágenes del backend

```bash
# 1. Compilar
./mvnw clean package -Dmaven.test.skip=true

# 2. Verificar qué se publicaría
./scripts/publish-images.sh --dry-run

# 3. Publicar
./scripts/publish-images.sh
```

### Publicar imagen de PostgreSQL

```bash
# La imagen no embebe POSTGRES_PASSWORD (se pasa en runtime)
# La versión SemVer X.Y.Z es obligatoria (ver reglas en AGENTS.md)
./scripts/publish-db-image.sh 1.4.1
```

### Probar login

```bash
./scripts/test-login.sh maria@localhost 1234
```

## Documentación

Para más información, consulta:

- **Release Flow**: Ver `AGENTS.md` sección "Release Flow (Docker images)"
- **Guía Docker**: `docs/docker/DOCKER_IMAGES_GUIDE.md`
- **Quick Start BCrypt**: `docs/security/QUICK_START_BCRYPT.md`

## Troubleshooting

### publish-images.sh falla con "No se publican imágenes SNAPSHOT"

La versión detectada del `pom.xml` contiene `-SNAPSHOT`. Ejecuta primero:
```bash
mvn release:prepare
```

### Script falla con "Backend no compilado"

Compila el backend primero:
```bash
./mvnw clean package -Dmaven.test.skip=true
```

### Usando Podman en lugar de Docker

Si usas Podman y tienes problemas con DNS (`UnknownHostException`):

```bash
# Usa el script de Podman Pod en lugar de podman-compose
./scripts/podman-pod.sh start
```

## Contribuir

Al agregar nuevos scripts:

1. Hazlos ejecutables: `chmod +x scripts/nuevo-script.sh`
2. Agrega documentación en este README
3. Incluye comentarios en el script
4. Maneja errores apropiadamente (`set -e`)
5. Usa colores para output (ver ejemplos existentes)
