# AGENTS.md - TFG UNIR Backend

## Stack
- Java 21 + Spring Boot **4.2.1** (parent) + Maven Wrapper (`./mvnw`). El BOM gestiona Spring Framework 7.1.1, Spring Security 7.2.1, Jackson 3.1.9 (`tools.jackson.*`; Jackson 2 solo es transitivo por jjwt), Hibernate 7.4.18, Tomcat 11.0.30 y pgjdbc 42.7.15. H2 en tests, PostgreSQL en producción.
- Único override de versión en `pom.xml`: `<glassfish-jaxb.version>4.0.10</glassfish-jaxb.version>`, porque Boot 4.2.1 todavía gestiona jaxb-ri 4.0.9 (CVE-2026-92877 XXE y CVE-2026-148633 FastInfoset, sin uso aquí). Mantenerlo hasta que el parent gestione ≥ 4.0.10 y revisarlo en cada subida de Boot (ver regla 9).
- springdoc-openapi 3.2.1 + webjar `swagger-ui` fijado a **5.34.1** (springdoc 3.2.1 trae 5.35.1; se conserva 5.34.1 ya validado, también con DOMPurify 3.4.17). `springdoc.swagger-ui.version` en `application.properties` (main y test) debe coincidir con `<swagger-ui.version>` del pom o `/swagger-ui/*` devuelve 404 (`OpenApiDocumentationIT`).
- rest-assured 6.3.0 mediante `rest-assured-bom` (Boot 4 ya no lo gestiona).
- En Boot 4 las test slices están en módulos propios: `spring-boot-data-jpa-test`, `spring-boot-jdbc-test`, `spring-boot-resttestclient` + `spring-boot-restclient`.
- Logging con `java.util.logging.Logger`, no SLF4J.
- SpotBugs 4.10.5 + FindSecBugs 1.14.0 + sb-contrib 7.7.4; configuración en `src/main/resources/spotbugs-exclude.xml`.

## Arquitectura y disposición
`src/main/java/eu/estilolibre/tfgunir/backend/`
- `controller/`: `LoginController` (`POST /api/auth`) y `UsuarioController` (`POST /api/usuarios`, `GET /api/usuarios/{id}/cursos`, `POST /api/usuarios/{id}/misCursosComprados`).
- El catálogo (`/api/cursos`, `/api/categorias`, `/api/valoraciones`) **no tiene controladores propios**: lo genera Spring Data REST (`spring-boot-starter-data-rest`, base `/api`) a partir de `repository/` y las entidades de `model/`. `RepositoryRestConfig` expone los ids.
- `service/UsuarioService`, `repository/` (JPA), `model/` entidades con Lombok `@Data`, `dto/` con respuestas inmutables como `record` y peticiones con Lombok `@Data` + validación Jakarta.
- `security/`: `WebSecurityConfig` (política deny-by-default), `JwtAuthenticationFilter`, `TokenService`, `LoginRateLimiter`, `RestSecurityHandlers`. `config/`: `SecurityConfig` (BCrypt + bean `Clock`), `OpenApiConfig`, `CorsConfig`, `RepositoryRestConfig`. `exception/`: `GlobalExceptionHandler`.
- Seguridad: API stateless con JWT en `Authorization: Bearer <token>`, CSRF desactivado. Público: `POST /api/auth`, `POST /api/usuarios`, lectura del catálogo, `/actuator/health`, `/actuator/info` y la página estática `/`. Todo lo demás exige token, incluidas las escrituras de Spring Data REST. `GET /api/usuarios` no está expuesto (404 con token, 401 sin él).
- Anti-IDOR: `GET /api/usuarios/{id}/cursos` y `POST /api/usuarios/{id}/misCursosComprados` comparan el id de la ruta con el del usuario del token; si no coincide (o el id no existe) responden 403.
- El filtro JWT exige que el usuario exista y tenga `estado = "A"`. El login limita intentos por IP (`auth.login.max-attempts` = 5, `auth.login.window` = PT15M) y responde 429 con `Retry-After`; un login correcto reinicia el contador. El email inexistente se compara contra un hash BCrypt señuelo para no filtrar cuentas por latencia. Contraseñas de registro entre 8 y 72 caracteres.
- Swagger/OpenAPI (`/swagger-ui/**`, `/v3/api-docs/**`) se protege con HTTP Basic (`SWAGGER_USER` / `SWAGGER_PASSWORD`); si faltan, queda cerrado (403).
- `JWT_SECRET` y `SPRING_DATASOURCE_PASSWORD` no tienen valor por defecto: sin ellas la aplicación no arranca. `APP_CORS_ALLOWED_ORIGINS` define los orígenes CORS.
- `pom.xml` sobreescribe `project.build.outputTimestamp` para que la página de estado no muestre 1980-02-01 (valor que fija el parent para builds reproducibles); `index.html` consume `/actuator/info` con `management.info.git.mode=simple`.

## Comandos
```bash
# Gate obligatorio antes de commitear (compilar + UT + SpotBugs)
./mvnw clean compile && ./mvnw test && ./mvnw compile spotbugs:check

# Un test unitario
./mvnw test -Dtest=UsuarioServiceTest
./mvnw test -Dtest=UsuarioServiceTest#metodo

# Un test de integración (perfil integration-tests, failsafe)
./mvnw -Pintegration-tests verify -Dit.test=LoginControllerIT

# Verificación completa (UT + IT + JaCoCo combinado en target/site/jacoco/index.html)
./mvnw clean verify -Pintegration-tests

# Escaneo profundo de dependencias (requiere NVD_API_KEY; el pom lo lee de ${env.NVD_API_KEY})
NVD_API_KEY=$NVD_API_KEY ./mvnw -Pdependency-check dependency-check:check

# Stack local con Podman (no usar podman-compose: falla la resolución DNS; exige POSTGRES_PASSWORD y JWT_SECRET en .env)
./scripts/podman-pod.sh start

# Seguridad local (build + SBOM + OSV + Trivy + Grype si están instalados + recheck)
./scripts/security-check.sh
./scripts/check-accepted-advisories.sh
```
- Los tests usan H2 en memoria (`src/test/resources/application-test.properties` con perfil `test` y `data.sql`); no requieren PostgreSQL ni Testcontainers. Los IT usan `@ActiveProfiles("test")`; `LoginRateLimiterIT` y `TokenServiceTest` sobrescriben propiedades con `@TestPropertySource`.
- **Los IT solo se ejecutan con el perfil `integration-tests`**: `./mvnw verify` sin perfil solo corre tests unitarios. En CI, `.github/workflows/maven.yml` lanza `mvn verify --file pom.xml` (solo UT) y `.github/workflows/sonarqube.yml` es quien ejecuta `mvn -B clean verify -Pintegration-tests`.
- `README.md` puede quedarse atrás en versiones; el `pom.xml`, los workflows y `scripts/` son la fuente fiable. `.kiro/steering/` también está desactualizado (Boot 3.4.12, MariaDB, `-DskipUTs`): prevalecen este `AGENTS.md`, el `pom.xml` y los workflows.

## Reglas no negociables
1. **TDD obligatorio**: primero un test que falle, luego el código de producción.
2. **Siempre rama**, nunca commits directos a `main`. Prefijos: `feature/`, `fix/`, `fix/remove-`, `security/`, `docs/`, `refactor/`, `chore/`.
3. **SpotBugs debe pasar** antes de commitear.
4. **Nunca registrar secretos** (contraseñas, tokens) en logs.
5. **Validar entradas** con anotaciones Jakarta (`@Valid`, `@NotBlank`, `@Email`, `@Size`).
6. **Actualizar la documentación antes de la PR** (ver flujo abajo).
7. **Sin valores por defecto para secretos**: `JWT_SECRET` y `SPRING_DATASOURCE_PASSWORD` son obligatorios y vienen del entorno (`.env`); no añadir valores por defecto en `application.properties`, `docker-compose.yml`, `scripts/` ni `.env.example` (lo comprueba `SecretsConfigurationTest`).
8. **No aprobar ni fusionar una PR con cualquier check fallido o pendiente, aunque GitHub lo marque como no obligatorio** ("Some non-required checks are failing" es NO-GO). Esperar a que estén verdes todos (tests unitarios/integración, SpotBugs, Codacy, CodeQL, Sonar, escaneos de seguridad); el ruleset no los exige, la responsabilidad es de quien fusiona.
9. **Verificar la resolución de Maven al tocar una versión gestionada o un override**: tras cambiar, añadir o retirar cualquier `<*.version>` o override, y antes de commit/push, confirmar la versión efectiva con `./mvnw dependency:tree` (o `help:evaluate` con el override ya retirado del pom) y ejecutar el gate de pre-commit. No deducir lo que gestiona el parent con un `help:evaluate` hecho con el override aún presente: devuelve el valor del propio override. No fiarse de que la CI lo detecte: Grype/OSV/Trivy/Snyk no detectaron CVE-2026-92877 con jaxb 4.0.9 en la PR #237 (se pusheó la retirada del override sin verificar y lo detectó `dependency:tree` antes del merge).
10. **Cada commit con la skill `codely-git-conventional-commit`**: cargarla antes de commitear y añadir siempre el trailer `Co-Authored-By: <tool> - <model.name> <model.version> (<reasoning_effort>) <noreply@…>` (p. ej. `Co-Authored-By: opencode - GLM-5.3 Flash (medium) <noreply@opencode.ai>`). En merges squash el trailer va en el cuerpo de la PR para que no se pierda. Ninguna herramienta lo comprueba (no hay hook `commit-msg`).

## Convenciones de código
- Inyección por constructor con campos `final`.
- `record` para respuestas inmutables; `@Data` (Lombok) para DTOs mutables y entidades.
- Nombres de test: `ClassNameTest` (unitario) y `ClassNameIT` (integración).
- JaCoCo excluye `model/`, `dto/`, `config/` y `*Application` (configurado en `pom.xml`; no añadir exclusiones nuevas).
- Cobertura mínima en Sonar: 80 % (actual ~99 %); informe combinado en `target/site/jacoco/index.html`.

## Flujo de release (imágenes Docker)

### Automatizado (recomendado)
Workflow `.github/workflows/release.yml` (`workflow_dispatch`):
1. Actions → *Release* → *Run workflow* con `release_version` (X.Y.Z) y `next_version` (X.Y.Z). Con `dry_run=true` prepara el release sin push, sin Docker y sin GitHub Release.
2. Ejecuta `mvn release:prepare`, sube `main` y el tag `vX.Y.Z`, construye el jar desde el tag, publica `spring-backend-tfg:X.Y.Z` + `latest` en Docker Hub y crea la GitHub Release con notas generadas.
3. La GitHub Release dispara `.github/workflows/deploy.yml` (despliegue en Coolify vía Tailscale; secretos `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET`, `COOLIFY_HOST`, `COOLIFY_URL`, `COOLIFY_TOKEN`, `COOLIFY_APP_UUID`). Si faltan secretos, ese workflow se omite con warning y queda el poller de la LAN. También admite `workflow_dispatch` con `tag=X.Y.Z`.

Secretos necesarios: `RELEASE_TOKEN` (PAT con *Contents: Read and write*; `main` tiene branch protection y el `GITHUB_TOKEN` del workflow no puede hacer push directo), `DOCKER_HUB_USERNAME` y `DOCKER_HUB_TOKEN`. Guía completa: `docs/releases/RELEASE_WORKFLOW.md`.

```bash
gh secret set RELEASE_TOKEN --repo isidromerayo/TFG_UNIR-backend

# Simular (no requiere RELEASE_TOKEN)
gh workflow run "Release" --repo isidromerayo/TFG_UNIR-backend \
  -f release_version=0.8.0 -f next_version=0.8.1 -f dry_run=true

# Release real
gh workflow run "Release" --repo isidromerayo/TFG_UNIR-backend \
  -f release_version=0.8.0 -f next_version=0.8.1
```

### Reglas de versionado de imágenes (obligatorias)
- **Tags inmutables**: nunca se reutiliza ni sobrescribe un tag publicado en Docker Hub. Cada publicación (`spring-backend-tfg` o `postgres-tfg`) crea una etiqueta nueva y actualiza `latest`.
- **`spring-backend-tfg`**: usa la versión SemVer `X.Y.Z` del `pom.xml` / release Maven; se publica con el workflow `Release`.
- **`postgres-tfg`**: SemVer estricto `MAJOR.MINOR.PATCH`:
  - **MAJOR**: cambios incompatibles (contrato de datos/volumen, migración mayor).
  - **MINOR**: cambios en los datos/seed (`db/postgresql/**`) o en la versión de PostgreSQL; también cambios relevantes de configuración/estructura de la imagen.
  - **PATCH**: reconstrucción de seguridad con los **mismos datos** y la **misma versión de PostgreSQL** (nuevo digest base, parches Debian/`apt-get upgrade`, CVE).
  - Ejemplos: `1.4 → 1.4.1` (parche de seguridad), `1.4.1 → 1.5.0` (nuevo seed o nueva versión de PostgreSQL), `1.5.0 → 2.0.0` (cambio incompatible).
  - Se publica solo con `workflow_dispatch` del workflow `Publish DB Image` y una versión explícita `X.Y.Z` (sin valor por defecto); el workflow valida el formato y rechaza tags existentes. `./scripts/publish-db-image.sh <version>` exige también `X.Y.Z`.
  - Nota histórica: `postgres-tfg:1.5` se publicó el 16/12/2026 antes de adoptar este criterio; su contenido equivale a `1.4.1` y solo se conserva como etiqueta heredada. Las versiones `1.0`–`1.4` usaban el esquema legado `X.Y`.

### Manual (respaldo)
```bash
./mvnw release:prepare
git checkout vX.Y.Z && ./mvnw clean package -Dmaven.test.skip=true
./scripts/publish-images.sh --dry-run   # verificar antes de publicar
./scripts/publish-images.sh
POSTGRES_PASSWORD=<password> ./scripts/publish-db-image.sh 1.4.1   # solo si hay cambios en la BD
git checkout main && git push origin main --tags
```

## Flujo de documentación
Actualizar la documentación afectada **antes del commit**:

| Tipo de cambio | Archivos a actualizar |
|----------------|-----------------------|
| Endpoint REST nuevo/modificado | `README.md` (sección API), anotaciones Swagger |
| Script nuevo en `scripts/` | `scripts/README.md` |
| Cambio en Docker/Dockerfile | `docs/docker/DOCKER_IMAGES_GUIDE.md`, `docker-compose.yml` y `scripts/podman-pod.sh` (pins de imágenes) |
| Cambio de seguridad | `docs/security/` correspondiente, `AGENTS.md` (vulnerabilidades conocidas) |
| Subida de dependencia | versiones en `pom.xml`, sección Stack de `AGENTS.md`, `README.md` (stack y comandos), `docs/docker/DOCKER_IMAGES_GUIDE.md` si afecta a imágenes |
| Funcionalidad o corrección nueva | `README.md` si es visible para el usuario |
| Retirada de código legacy | Todas las referencias a archivos/comandos eliminados |

**Lista de comprobación antes de la PR:**
- [ ] Documentación afectada actualizada
- [ ] `grep -r "removed-feature" docs/ scripts/ README.md` sin referencias obsoletas
- [ ] Sin enlaces rotos a archivos eliminados
- [ ] Sección Stack de `AGENTS.md` actualizada si cambiaron dependencias
- [ ] Escaneo de referencias obsoletas: `grep -rn "skipUTs\|maria_db\|app_db\|Spring Boot 3" README.md docs/ STRUCTURE.md` sin resultados fuera de docs marcados como legacy o históricos
- [ ] Tono homogéneo: notas de docs y descripciones de PR en tono neutro/informativo (procedimiento, no alarma); el formato de advertencia solo para avisos críticos reales
- [ ] Castellano de España natural: sin calcos del inglés ni latinismos ('vía', 'red de seguridad', 'sobrevivir a un merge'); idioma uniforme en todo el fichero

### Auditoría de documentación (migraciones de Spring Boot)
Tras cada migración mayor/menor de Spring Boot, hacer una revisión de consistencia global:
1. `grep -rn "Spring Boot 3\|Boot 4\.0\|skipUTs\|maria_db\|app_db\|3306" README.md docs/ STRUCTURE.md AGENTS.md` — las referencias a versiones anteriores solo pueden quedar en docs históricos (`docs/migration/`, changelogs) o guías marcadas como legacy.
2. Verificar que los comandos documentados existen en `pom.xml` (p. ej. `-DskipUTs` puede no existir; failsafe/surefire también respetan `skipTests`).
3. Verificar que las salidas de ejemplo (nombres de contenedores, puertos, tabla de tags) coinciden con `docker-compose.yml` y `scripts/`.
4. Verificar que la tabla de tags de `docs/docker/DOCKER_IMAGES_GUIDE.md` refleja la versión actual de Boot.

## Seguridad y SCA
Estado actual: **0 vulnerabilidades reales** en el classpath y **1 advisory aceptado** (registro en `docs/security/accepted-advisories.md`; excepción OSV en `osv-scanner.toml`). Informes por fecha en `docs/security/informe-vulnerabilidades-*.md`.

- **`.github/workflows/sca.yml`** (SCA sobre SBOM): construye el JAR, genera un SBOM CycloneDX con Syft y lo comparten Grype, OSV Scanner y Trivy en jobs independientes, cada uno con gate duro en PRs y recheck de advisories aceptados. Disparadores: push, pull_request, cron diario (`0 2 * * *`) y `workflow_dispatch`; el evento `release` solo ejecuta `release-sbom`. Escanear el SBOM evita que las herramientas resuelvan dependencias contra Maven Central (429). Trivy además revisa secretos y misconfiguraciones en modo informativo.
- **`.github/workflows/codeql.yml`** (SAST): `java-kotlin` (`build-mode: manual`, compila con `./mvnw -B -DskipTests package`) y `actions` (`build-mode: none`); push/PR a `main` y cron semanal. Detalle: `docs/security/sast-codeql.md`.
- **`.github/workflows/owasp-dependency-check-maven.yml`**: escaneo profundo con NVD; solo cron semanal (`0 3 * * 0`) y `workflow_dispatch`. Requiere `NVD_API_KEY` en **ambos** almacenes de secretos: Actions y Dependabot (los PRs de Dependabot solo leen el suyo; si falta, el escaneo se omite). Se ejecuta con `-DfailOnError=false` para tolerar caídas de NVD; si usa datos cacheados, el informe puede estar incompleto. Al final ejecuta `./scripts/check-accepted-advisories.sh`.
- **Versiones de herramientas**: `.sca-tools.env` es la fuente única para Syft y Grype (los workflows las cargan en `GITHUB_ENV`; no fijar literales). OSV Scanner y Trivy van fijados en `sca.yml` (referencias de acción con SHA completo).
- **Excepciones**: `.grype.yaml` (Grype) y `osv-scanner.toml` (OSV Scanner) solo pueden contener reglas con una entrada de igual `id` en `docs/security/accepted-advisories.md`; `scripts/check-accepted-advisories.sh` falla si falta o si ya hay versión parcheada. Un CVE sin parche publicado solo se acepta si se documenta motivo, alcance y ruta de dependencia, y se revisa en cada iteración; en cuanto exista parche, se sube la dependencia o el override y se retira la excepción en la misma PR.
- **Advisory aceptado actual**: `GHSA-j78m-9g88-c867` / `CVE-2026-142242` (`io.jsonwebtoken:jjwt-impl` 0.13.0, HIGH — descompresión JWE sin límite, agotamiento de memoria): sin versión parcheada publicada (0.13.0 es la última y afecta a todas las anteriores). El backend solo valida JWS HS256 con `parseSignedClaims` y no procesa JWE comprimidos, por lo que el camino vulnerable no es alcanzable. Excepción en `osv-scanner.toml`, detectada en el SCA programado del 24-12-2026 (`informe-vulnerabilidades-2026-12-24.md`); caduca con el recheck al publicarse un fix.
- **Falsos positivos conocidos de Dependency-Check (CPE)**: `CVE-2026-47849`/`CVE-2026-47850` sobre `spring-boot-data-rest` (el matcher de CPE lo confunde con Spring Data REST; la librería real `spring-data-rest-webmvc/core` está corregida) y `CVE-2022-31691` sobre `spring-boot-devtools` (afecta a las extensiones de IDE, no a devtools; además es dev-only y no está en el jar).
- **Limitación**: dependency-check, OSV y Trivy pueden tardar semanas en incorporar avisos nuevos. Revisar `spring.io/security` tras cada publicación mensual de Spring (ciclo mensual desde 2026), no solo los informes de los escáneres.
- **Detalle**: `docs/security/sca-tooling.md`, `docs/security/README.md`.

## Herramientas
- JUnit 5 + Mockito + AssertJ; `@DataJpaTest`, `@SpringBootTest(webEnvironment = RANDOM_PORT)` y RestAssured en ITs.
- SonarCloud: https://sonarcloud.io/project/overview?id=isidromerayo_TFG_UNIR-backend

## Skills
- Repositorio: `springboot-tdd`, `springboot-security`, `springboot-patterns`, `java-spring-development`, `xp-tdd-practices`, `testing-standards`, `action-tdd`, `task-validate`, `task-testing-review`.
- Globales (`~/.agents/skills`): `codely-git-conventional-commit` (commits), `codely-doc-create`, `codely-plan-create-gitlab`, `codely-plan-phase-implement-gitlab`, `find-skills`.

---
**Actualizado:** 2026-12-24
