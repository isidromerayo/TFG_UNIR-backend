# Guía de Imágenes Docker

## Introducción

Este proyecto proporciona imágenes Docker para el backend y la base de datos PostgreSQL:

1. **Descargar desde Docker Hub** (recomendado) - Imágenes pre-construidas
2. **Construir localmente** - Para desarrollo o personalización

### Release Flow

```bash
# 1. Preparar release (elimina -SNAPSHOT, crea tag vX.Y.Z)
mvn release:prepare

# 2. Compilar desde el tag
git checkout vX.Y.Z && ./mvnw clean package -Dmaven.test.skip=true

# 3. Publicar backend (valida que NO sea SNAPSHOT)
./scripts/publish-images.sh

# 4. Verificar lo que se publicaría sin ejecutar
./scripts/publish-images.sh --dry-run

# 5. (Opcional) Publicar BD si hay cambios; versión SemVer X.Y.Z obligatoria
# La contraseña no se embebe en la imagen; se pasa en runtime
./scripts/publish-db-image.sh 1.6.0

# 6. Volver a main y subir tags
git checkout main && git push origin main --tags
```

### Reglas de versionado de `postgres-tfg` (obligatorias)

`postgres-tfg` usa SemVer estricto `MAJOR.MINOR.PATCH`:

- **MAJOR**: cambios incompatibles (contrato de datos/volumen, migración mayor).
- **MINOR**: cambios en los datos/seed (`db/postgresql/**`) o en la versión de PostgreSQL
  (p. ej. 17 → 18), o cambios relevantes de estructura/configuración de la imagen.
- **PATCH**: reconstrucción de seguridad con los **mismos datos** y la **misma versión de
  PostgreSQL** (nuevo digest base, parches Debian/`apt-get upgrade`, CVE).
- **Tags inmutables**: nunca se reutiliza ni sobrescribe una etiqueta publicada; cada publicación
  crea un tag nuevo y `latest` apunta a la última versión.
- **Publicación explícita**: solo mediante `workflow_dispatch` del workflow `Publish DB Image`
  indicando la versión `X.Y.Z` (sin valor por defecto, sin disparo automático en push). El workflow
  rechaza formatos inválidos y etiquetas ya existentes. El script local
  `./scripts/publish-db-image.sh <version>` exige la versión `X.Y.Z` con el mismo formato.

Ejemplos: `1.4 → 1.4.1` (parche de seguridad), `1.4.1 → 1.5.0` (nuevo seed o cambio de versión
PostgreSQL), `1.5.0 → 2.0.0` (cambio incompatible).

> **Histórico**: `postgres-tfg:1.5` se publicó el 16/12/2026 antes de adoptar SemVer `X.Y.Z`; su
> contenido equivale a `1.4.1` y se conserva solo como etiqueta heredada. Las etiquetas `1.0`–`1.4`
> usaban el esquema legado `X.Y`.

---

## Opción 1: Usar Imágenes de Docker Hub (Recomendado)

### Ventajas
- ✅ Rápido y fácil
- ✅ No requiere compilación
- ✅ Imágenes probadas y verificadas
- ✅ Actualizaciones automáticas con `:latest`

### Descargar Imágenes

```bash
# Con Docker
docker pull isidromerayo/postgres-tfg:1.6.0
docker pull isidromerayo/spring-backend-tfg:0.8.0

# Con Podman
podman pull docker.io/isidromerayo/postgres-tfg:1.6.0
podman pull docker.io/isidromerayo/spring-backend-tfg:0.8.0
```

### Usar con Docker Compose

El archivo `docker-compose.yml` ya está configurado para usar estas imágenes:

```yaml
services:
  postgres_db:
    image: "isidromerayo/postgres-tfg:1.6.0"
    # ...

  api_service:
    image: "isidromerayo/spring-backend-tfg:0.8.0"
    # ...
```

Simplemente ejecuta:

```bash
cp .env.example .env   # y sustituye los CHANGE_ME_*
docker compose up -d
```

> ⚠️ **Variables obligatorias**: `docker-compose.yml` no define valores por defecto para los
> secretos. `POSTGRES_PASSWORD` y `JWT_SECRET` deben existir (en `.env` o en el entorno) o compose
> aborta con un mensaje claro. Genera el JWT con `openssl rand -base64 64`.

### Usar con Podman Pod

```bash
# El script ya está configurado para usar imágenes de Docker Hub
# Exige POSTGRES_PASSWORD y JWT_SECRET en .env (aborta si faltan)
./scripts/podman-pod.sh start
```

---

## Opción 2: Construir Imágenes Localmente

### Ventajas
- ✅ Control total sobre el código
- ✅ Personalización posible
- ✅ No requiere cuenta de Docker Hub
- ✅ Ideal para desarrollo

### Requisitos

- Docker o Podman instalado
- Maven 3.6+
- Java 21+

### Construcción Paso a Paso

#### 1. Compilar el Backend

```bash
cd TFG_UNIR-backend
./mvnw clean package -Dmaven.test.skip=true
```

Esto genera `target/backend.jar` (~60MB)

#### 2. Construir Imagen de PostgreSQL

La imagen no embebe `POSTGRES_PASSWORD` — se pasa en runtime mediante `docker-compose.yml` o `podman-pod.sh`.

**Con Docker:**
```bash
docker build -f Dockerfile-db-postgresql \
    -t isidromerayo/postgres-tfg:1.6.0 .
docker tag isidromerayo/postgres-tfg:1.6.0 isidromerayo/postgres-tfg:latest
```

**Con Podman:**
```bash
podman build -f Dockerfile-db-postgresql \
    -t localhost/isidromerayo/postgres-tfg:1.6.0 .
podman tag localhost/isidromerayo/postgres-tfg:1.6.0 localhost/isidromerayo/postgres-tfg:latest
```

#### 3. Construir Imagen del Backend

**Con Docker:**
```bash
docker build --build-arg VERSION=0.8.0 -t isidromerayo/spring-backend-tfg:0.8.0 .
docker tag isidromerayo/spring-backend-tfg:0.8.0 isidromerayo/spring-backend-tfg:latest
```

**Con Podman:**
```bash
podman build --build-arg VERSION=0.8.0 -t localhost/isidromerayo/spring-backend-tfg:0.8.0 .
podman tag localhost/isidromerayo/spring-backend-tfg:0.8.0 localhost/isidromerayo/spring-backend-tfg:latest
```

> **Nota**: el `Dockerfile` aplica una capa `apt-get upgrade` sobre la imagen base
> `eclipse-temurin:21-jre` (digest fijado) para incluir los parches de seguridad de Ubuntu
> pendientes de reconstrucción upstream (p. ej. CVE-2026-136270 en `libc6`). Sin ella, el gate
> SCA (`only-fixed`) del workflow Release falla en cuanto Ubuntu publica el parche.
>
> **Actualización 16/12/2026**: se actualizaron los digests base de ambos Dockerfiles
> (`eclipse-temurin:21-jre` y `postgres:17`) y el `Dockerfile` del backend elimina `/usr/bin/pebble`
> (binario no usado de la base Ubuntu 26.04, compilado con Go 1.27.3: GO-2026-7037/7038/7051/7052),
> corrigiendo los hallazgos HIGH del cron SCA sobre las imágenes publicadas. Publicadas el
> 16/12/2026 la release backend `0.7.10` y `postgres-tfg` `1.4.1` con ambas correcciones.

#### 4. Verificar Imágenes Construidas

**Con Docker:**
```bash
docker images | grep isidromerayo
```

**Con Podman:**
```bash
podman images | grep isidromerayo
```

Deberías ver:
```
isidromerayo/postgres-tfg          1.6.0      ...    ...    ...
isidromerayo/postgres-tfg          latest   ...    ...    ...
isidromerayo/spring-backend-tfg   0.8.0   ...    ...    ...
isidromerayo/spring-backend-tfg   latest   ...    ...    ...
```

### Usar Imágenes Locales

#### Con Docker Compose

Si construiste con Docker, el `docker-compose.yml` funcionará directamente:

```bash
docker compose up -d
```

#### Con Podman Pod

Actualiza `scripts/podman-pod.sh`:

```bash
API_SERVICE_IMAGE="localhost/isidromerayo/spring-backend-tfg:0.8.0"
```

Luego ejecuta:

```bash
./scripts/podman-pod.sh start
```

---

## Publicar Imágenes en Docker Hub

### Requisitos

- Cuenta en [Docker Hub](https://hub.docker.com/)
- Autenticación configurada (`docker login` o `podman login`)
- Backend compilado (`./mvnw clean package -Dmaven.test.skip=true`)

### Publicar imagen del backend

```bash
# Verificar qué se publicaría (sin ejecutar)
./scripts/publish-images.sh --dry-run

# Publicar
./scripts/publish-images.sh
```

El script:
- Extrae la versión del `pom.xml`
- Rechaza versiones SNAPSHOT
- Construye con `--build-arg VERSION`
- Publica con tags `:version` y `:latest`

### Publicar imagen de PostgreSQL

```bash
# La imagen no embebe POSTGRES_PASSWORD — se pasa en runtime
./scripts/publish-db-image.sh 1.6.0
```

### Publicación manual

Si prefieres hacerlo manualmente:

```bash
# Backend
docker build --build-arg VERSION=0.8.0 -t isidromerayo/spring-backend-tfg:0.8.0 .
docker push isidromerayo/spring-backend-tfg:0.8.0
docker push isidromerayo/spring-backend-tfg:latest

# PostgreSQL (POSTGRES_PASSWORD se pasa en runtime, no en el build)
docker build -f Dockerfile-db-postgresql \
    -t isidromerayo/postgres-tfg:1.6.0 .
docker push isidromerayo/postgres-tfg:1.6.0
docker push isidromerayo/postgres-tfg:latest
```

---

## Comparación de Opciones

| Aspecto | Docker Hub | Local |
|---------|------------|-------|
| **Velocidad** | ⚡ Rápido (solo descarga) | 🐌 Lento (compilar + construir) |
| **Requisitos** | Docker/Podman | Docker/Podman + Maven + Java |
| **Espacio** | ~200MB descarga | ~200MB + ~500MB build |
| **Personalización** | ❌ No | ✅ Sí |
| **Cuenta Docker Hub** | ❌ No necesaria | ❌ No necesaria |
| **Ideal para** | Producción, testing | Desarrollo, personalización |

---

## Versiones Disponibles

### PostgreSQL

| Tag | Descripción |
|-----|-------------|
| `1.6.0` | PostgreSQL 18.7, publicación del 23/12/2026 (#240); digest base `postgres:18@sha256:5bf055c…`, capa `apt-get upgrade` de parches Debian |
| `1.4.1` | PostgreSQL 17, publicación del 16/12/2026; digest base actualizado y `shadow` 1:4.17.5 (CVE-2026-150246, HIGH). Primer tag SemVer `X.Y.Z` de `postgres-tfg` |
| `1.5` | Etiqueta histórica heredada del 16/12/2026 (esquema anterior `X.Y`); mismo contenido que `1.4.1`, no usar en nuevas configuraciones |
| `1.4` | PostgreSQL 17 (10/12/2026) con la capa `apt-get upgrade` de parches Debian del `Dockerfile-db-postgresql` (#220) |
| `1.2` – `1.3` | Republicaciones con la misma estructura; `1.3` (05/12/2026) ya incluye la capa de parcheo Debian |
| `1.1` | PostgreSQL 17, sin `POSTGRES_PASSWORD` embebida (se pasa en runtime) |
| `latest` | Referencia a la última versión (`1.6.0`) |
| `1.0` | ⚠️ Versión antigua con `POSTGRES_PASSWORD` embebida en el build |

### Backend

| Tag | Descripción |
|-----|-------------|
| `0.8.0` | Spring Boot 4.2.1 (Framework 7.1.1, Security 7.2.1, Data 2026.1.1), publicación del 23/12/2026 (#237); incluye Dockerfile de BD a PostgreSQL 18 y documentación al día |
| `0.7.10` | Release del 16/12/2026: incluye jaxb-ri 4.0.10 (CVE-2026-92877), digests base actualizados y eliminación de `pebble` vulnerable (GO-2026-7037/7038/7051/7052) |
| `0.7.9` | Spring Boot 4.1.3 + Tomcat 11.0.30, pgjdbc 42.7.15 y libc6 parcheado en la base (release de seguridad, 10/12/2026) |
| `0.7.7` | Spring Boot 4.1.3 (30/11/2026; base con libc6 vulnerable — ver nota) |
| `0.7.2` – `0.7.6` | Spring Boot 4.1.2 |
| `latest` | Referencia a la última versión (`0.8.0`) |
| `0.7.1` | Spring Boot 4.1.1 |

> El tag git **v0.7.8 existe pero no tiene imagen ni GitHub Release**: el intento de publicación
> del 10/12/2026 fue bloqueado por el gate Grype del workflow Release (CVE-2026-136270, HIGH, en
> `libc6` de la imagen base). Se documentó en el fix #225 (capa `apt-get upgrade` en el `Dockerfile`)
> y la release siguiente, **0.7.9**, es la primera que lleva el parche. El tag queda como histórico.

---

## Verificación de Imágenes

### Verificar Versión del Backend

```bash
# Inspeccionar imagen
docker inspect isidromerayo/spring-backend-tfg:0.8.0 | grep -A 5 "Env"

# Ejecutar y verificar logs
docker run --rm isidromerayo/spring-backend-tfg:0.8.0 | head -20
```

---

## Troubleshooting

### Error: "manifest unknown"

**Problema:** La imagen no existe en Docker Hub

**Solución:** Construir localmente o esperar a que se publique

```bash
# Construir localmente
./mvnw clean package -Dmaven.test.skip=true
docker build -f Dockerfile-db-postgresql -t isidromerayo/postgres-tfg:1.6.0 .
docker build --build-arg VERSION=0.8.0 -t isidromerayo/spring-backend-tfg:0.8.0 .
```

### Error: "unauthorized: incorrect username or password"

**Problema:** No estás autenticado en Docker Hub

**Solución:** Autenticarse

```bash
docker login
# o
podman login docker.io
```

### Error: "no space left on device"

**Problema:** No hay espacio en disco

**Solución:** Limpiar imágenes antiguas

```bash
# Ver espacio usado
docker system df

# Limpiar imágenes no usadas
docker image prune -a

# Limpiar todo (cuidado!)
docker system prune -a --volumes
```

### Imágenes Locales vs Docker Hub

**Problema:** Confusión entre imágenes locales y de Docker Hub

**Solución:** Usar prefijos claros

- `localhost/nombre:tag` - Imagen local (Podman)
- `nombre:tag` - Imagen local (Docker)
- `docker.io/nombre:tag` - Imagen de Docker Hub

---

## Actualización de Imágenes

### Actualizar desde Docker Hub

```bash
# Detener servicios
docker compose down

# Actualizar imágenes
docker compose pull

# Reiniciar
docker compose up -d
```

### Reconstruir Localmente

```bash
# Detener servicios
docker compose down

# Recompilar backend
./mvnw clean package -Dmaven.test.skip=true

# Reconstruir imágenes
docker build -f Dockerfile-db -t isidromerayo/mariadb-tfg:0.1.0 .
docker build -t isidromerayo/spring-backend-tfg:0.4.0 .

# Reiniciar
docker compose up -d
```

---

## Mejores Prácticas

### Para Desarrollo

1. ✅ Construir imágenes localmente
2. ✅ Usar tags específicos (no `:latest`)
3. ✅ Reconstruir después de cambios en código
4. ✅ Limpiar imágenes antiguas regularmente

### Para Producción

1. ✅ Usar imágenes de Docker Hub
2. ✅ Usar tags de versión específicos
3. ✅ Verificar checksums de imágenes
4. ✅ Implementar escaneo de vulnerabilidades

### Para CI/CD

1. ✅ Construir en pipeline
2. ✅ Ejecutar tests antes de publicar
3. ✅ Usar tags semánticos (major.minor.patch)
4. ✅ Mantener changelog actualizado

---

## Referencias

- [Dockerfile-db-postgresql](../../Dockerfile-db-postgresql) - Dockerfile de PostgreSQL
- [Dockerfile](../../Dockerfile) - Dockerfile del Backend
- [docker-compose.yml](../../docker-compose.yml) - Configuración Docker Compose
- [scripts/publish-images.sh](../../scripts/publish-images.sh) - Publicar imagen del backend
- [scripts/publish-db-image.sh](../../scripts/publish-db-image.sh) - Publicar imagen de PostgreSQL
- [AGENTS.md](../../AGENTS.md) - Release Flow

---

## Soporte

### Documentación
- [AGENTS.md](../../AGENTS.md) - Release Flow y reglas del proyecto
- [scripts/README.md](../../scripts/README.md) - Documentación de scripts
- [docs/security/](../security/) - Documentación de seguridad

### Comunidad
- GitHub Issues - Reportar problemas
- Pull Requests - Contribuir mejoras
