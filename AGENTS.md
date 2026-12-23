# AGENTS.md - TFG UNIR Backend

## Stack
- Java 21 + Spring Boot 4.2.1 + Maven 3.10.3 (`./mvnw`) — 4.0.8 → 4.1.1 el 2026-09-13; 4.1.1 → 4.1.2 el 2026-10-30; 4.1.2 → 4.1.3 el 2026-11-30; 4.1.3 → 4.1.4 el 2026-12-18 (avisos de Spring del 17-12); 4.1.4 → 4.2.1 el 2026-12-23 (#237)
- Spring Framework 7.1.1, Spring Security 7.2.1, Jackson 3.1.9 y Hibernate 7.4.18: gestionados por Boot 4.2.1, **sin overrides**
- **Tomcat 11.0.30 y pgjdbc 42.7.15 gestionados por el BOM de Boot** (los overrides `<tomcat.version>` y `<postgresql.version>` se retiraron al absorberlos el parent en 4.1.4; 4.2.1 los mantiene)
- **jaxb-ri 4.0.10 por override** (`<glassfish-jaxb.version>`): **Boot 4.2.1 sigue gestionando 4.0.9**, afectado por CVE-2026-92877 (XXE) y CVE-2026-148633 (FastInfoset, sin uso aquí); fix 4.0.10 publicado el 10-12 (detección: recheck `accepted-advisories` del SCA del 15-12). El override se mantiene hasta que el parent suba a ≥ 4.0.10 — verificar con `dependency:tree` en cada bump del parent (ver regla 9)
- Jackson 3 (`tools.jackson.*`) **3.1.9** (gestionado por Boot 4.2.1); Jackson 2 solo transitivo (jjwt)
- Test slices modulares: `spring-boot-data-jpa-test`, `spring-boot-jdbc-test`, `spring-boot-resttestclient` + `spring-boot-restclient`
- rest-assured 6.3.0 vía `rest-assured-bom` (Boot 4 ya no lo gestiona), springdoc-openapi 3.2.1 + swagger-ui 5.34.1 (override: DOMPurify 3.4.17)
- Gotcha: `springdoc.swagger-ui.version` en `src/main/resources/application.properties` debe coincidir con `<swagger-ui.version>` del pom.xml, o `/swagger-ui/*` devuelve 404 (lo detecta `OpenApiDocumentationIT`)
- H2 (tests), PostgreSQL (prod)
- JWT auth, CSRF disabled, stateless API
  - Token validado por `security/JwtAuthenticationFilter`; `WebSecurityConfig` aplica
    **deny-by-default** (catálogo y login/registro públicos; escrituras y datos de usuario con token)
  - `GET/POST /api/usuarios/{id}/cursos|misCursosComprados` exigen ser el propietario (anti-IDOR, 403)
- Login hardening: `security/LoginRateLimiter` (`auth.login.max-attempts` / `auth.login.window`) y
  contraseñas de 8-72 caracteres al registrarse; sin enumeración de cuentas por latencia
- Logging: `java.util.logging.Logger` (not SLF4J)
- Security plugins: SpotBugs 4.10.5 + FindSecBugs 1.14.0 + sb-contrib 7.7.4

## Package Layout
`src/main/java/eu/estilolibre/tfgunir/backend/`
- `controller/` REST, `service/` business logic, `repository/` JPA
- `model/` entities, `dto/` records for responses, Lombok for requests
- `security/` JWT filters, `config/`, `exception/` global handler

## Essential Commands
```bash
# Compile + unit tests + SpotBugs (run before commit)
./mvnw clean compile && ./mvnw test && ./mvnw compile spotbugs:check

# Single test
./mvnw test -Dtest=UsuarioServiceTest
./mvnw -Pintegration-tests verify -Dit.test=LoginControllerIT

# Full verification with coverage
./mvnw clean verify -Pintegration-tests

# Vulnerability scan (requires NVD_API_KEY; el pom la lee de ${env.NVD_API_KEY})
NVD_API_KEY=$NVD_API_KEY ./mvnw -Pdependency-check dependency-check:check
```

## Non-Negotiable Rules
1. **TDD mandatory** - failing test before production code
2. **Always create a branch** - never work directly on `main`:
   - `feature/` — new functionality
   - `fix/` — bug fixes
   - `fix/remove-` — removing legacy code/dependencies
   - `security/` — vulnerability fixes (third-party or project)
   - `docs/` — documentation-only changes
   - `refactor/` — code restructuring
   - `chore/` — maintenance (deps, CI, config)
3. **SpotBugs must pass** before commit
4. **Never log secrets** (passwords, tokens)
5. **Validate inputs** with Jakarta annotations (`@Valid`, `@NotBlank`, `@Email`)
6. **Update docs before PR** - review and update affected documentation (see Documentation Workflow)
7. **No secret defaults** - `JWT_SECRET` y `SPRING_DATASOURCE_PASSWORD` son obligatorios y vienen del
   entorno (`.env`); no añadas valores por defecto en `application.properties`, `docker-compose.yml`,
   `scripts/` ni `.env.example` (lo verifica `SecretsConfigurationTest`)
8. **Never approve or merge a PR with any failing or pending check — including checks GitHub
   marks as non-required** ("Some non-required checks are failing" is a NO-GO). Wait until every
   check is green (unit/integration tests, SpotBugs, Codacy, CodeQL, Sonar, security scans);
   the ruleset does not enforce them, the responsibility is on the person or agent merging.
9. **Verifica la resolución de Maven tras tocar una versión gestionada o un override** — cualquier
   cambio en las propiedades `<*.version>` gestionadas por el parent (añadir, cambiar o retirar un
   override) exige, **después** del cambio y **antes** de commit/push: (a) confirmar la versión
   efectiva con `./mvnw dependency:tree` (o `help:evaluate` con el override YA retirado del pom),
   y (b) el gate de pre-commit (`./mvnw clean compile && ./mvnw test && ./mvnw compile
   spotbugs:check`). No concluyas lo que gestiona el parent a partir de un `help:evaluate`
   ejecutado con el override aún presente: devuelve el valor del propio override. Y no te fies
   de que la CI lo detecte: Grype/OSV/Trivy/Snyk no detectaron CVE-2026-92877 con jaxb 4.0.9 en la
   PR #237. (Incidente 2026-12-23: se pusheó la retirada del override sin verificar; lo detectó
   `dependency:tree` antes del merge.)
10. **Genera cada commit con la skill `codely-git-conventional-commit`** — la skill está
    inventariada en la sección *Skills* y es la forma de generar commits: carga su instrucción
    **antes** de commitear y añade siempre el trailer
    `Co-Authored-By: <tool> - <model.name> <model.version> (<reasoning_effort>) <noreply@…>`
    que identifica la herramienta y el modelo que lo generó (p. ej.
    `Co-Authored-By: opencode - GLM-5.3 Flash (medium) <noreply@opencode.ai>`). En los merges
    squash, el trailer va en el cuerpo de la PR para que no se pierda en el mensaje final.
    Ninguna herramienta lo comprueba (no hay hook `commit-msg`): la responsabilidad es de
    quien commitea, igual que en la regla 8.
## Code Conventions
- Constructor injection with `final` fields
- `record` for immutable responses, `@Data` (Lombok) for mutable DTOs/entities
- Test naming: `ClassNameTest` (unit), `ClassNameIT` (integration)
- JaCoCo excludes: `model/`, `dto/`, `config/` (pom.xml exclusions - do not add new ones)

## Release Flow (Docker images)

### Automatizado (recomendado)

Workflow **`.github/workflows/release.yml`** (`workflow_dispatch`):

1. Actions → *Release* → *Run workflow* con `release_version` (p. ej. `0.8.0`) y
   `next_version` (p. ej. `0.8.1`). `dry_run` prepara el release sin push, sin Docker y sin GitHub Release.
2. Hace `mvn release:prepare`, sube `main` + tag `vX.Y.Z`, construye el jar desde el tag, publica
   `spring-backend-tfg:X.Y.Z` + `latest` en Docker Hub y crea la GitHub Release con notas generadas.

**Requisito**: secret `RELEASE_TOKEN` (PAT con *Contents: Read and write*). `main` tiene branch
protection y el `GITHUB_TOKEN` del workflow no puede hacer push directo; un PAT de admin sí
(`enforce_admins=false`). Se usan además `DOCKER_HUB_USERNAME` / `DOCKER_HUB_TOKEN`.
Pasos de configuración, cómo lanzarlo (UI/CLI), `dry_run`, fallback manual y troubleshooting:
**`docs/releases/RELEASE_WORKFLOW.md`**.

```bash
# Conceder el PAT al repo (una vez). Alternativa sin PAT: añadir la app GitHub Actions
# a la lista de bypass de la branch protection de main.
gh secret set RELEASE_TOKEN --repo isidromerayo/TFG_UNIR-backend

# Simular (no requiere RELEASE_TOKEN)
gh workflow run "Release" --repo isidromerayo/TFG_UNIR-backend \
  -f release_version=0.8.0 -f next_version=0.8.1 -f dry_run=true

# Release real
gh workflow run "Release" --repo isidromerayo/TFG_UNIR-backend \
  -f release_version=0.8.0 -f next_version=0.8.1
```

### Reglas de versionado de imágenes (obligatorias)

- **Tags inmutables**: nunca se reutiliza ni sobrescribe un tag ya publicado en Docker Hub.
  Cada publicación (`spring-backend-tfg` o `postgres-tfg`) crea una etiqueta nueva y actualiza
  `latest` a la última publicada.
- **`spring-backend-tfg`**: usa la versión SemVer `X.Y.Z` del `pom.xml` / release Maven y se
  publica con el workflow `Release`.
- **`postgres-tfg`**: usa SemVer estricto `MAJOR.MINOR.PATCH`:
  - **MAJOR**: cambios incompatibles (contrato de datos/volumen, migración mayor).
  - **MINOR**: cambios en los datos/seed (`db/postgresql/**`) o en la versión de PostgreSQL
    (p. ej. 17 → 18); también cambios relevantes de configuración/estructura de la imagen.
  - **PATCH**: reconstrucción de seguridad con los **mismos datos** y la **misma versión de
    PostgreSQL** (nuevo digest base, parches Debian/`apt-get upgrade`, CVE).
  - Ejemplos: `1.4 → 1.4.1` (parche de seguridad), `1.4.1 → 1.5.0` (nuevo seed o cambio de
    versión PostgreSQL), `1.5.0 → 2.0.0` (cambio incompatible).
  - Se publica **solo** con `workflow_dispatch` de `Publish DB Image` y una versión explícita
    `X.Y.Z` (sin valor por defecto); el workflow valida el formato y rechaza tags existentes.
    El script local `./scripts/publish-db-image.sh <version>` exige igualmente la versión `X.Y.Z`.
  - Nota histórica: `postgres-tfg:1.5` se publicó el 16/12/2026 antes de adoptar este criterio;
    su contenido equivale a `1.4.1` y se conserva solo como etiqueta heredada. Las versiones
    `1.0`–`1.4` usaban el esquema legado `X.Y`.

### Manual (fallback)

```bash
# 1. Preparar release (elimina -SNAPSHOT, crea tag vX.Y.Z, sube a next SNAPSHOT)
mvn release:prepare

# 2. Compilar desde el tag
git checkout vX.Y.Z && ./mvnw clean package -Dmaven.test.skip=true

# 3. Publicar backend (valida que NO sea SNAPSHOT)
./scripts/publish-images.sh

# 4. Verificar lo que se publicaría sin ejecutar
./scripts/publish-images.sh --dry-run

# 5. (Opcional) Publicar BD si hay cambios estructurales
POSTGRES_PASSWORD=<password> ./scripts/publish-db-image.sh 1.4.1

# 6. Volver a main y subir tags
git checkout main && git push origin main --tags
```

## Documentation Workflow

When making changes, update the affected docs **before commit**:

| Change type | Files to update |
|-------------|-----------------|
| New/modified REST endpoint | `README.md` (API section), Swagger annotations |
| New script in `scripts/` | `scripts/README.md` |
| Docker/Dockerfile change | `docs/docker/DOCKER_IMAGES_GUIDE.md`, `docker-compose.yml` |
| Security change | `docs/security/` relevant file, `AGENTS.md` Known Vulnerabilities |
| Dependency upgrade | `pom.xml` versions, `AGENTS.md` Stack section, `README.md` (stack, comandos), `docs/docker/DOCKER_IMAGES_GUIDE.md` si afecta a imágenes |
| New feature/bugfix | `README.md` if user-facing |
| Removing legacy code | Update all references to removed files/commands |

**Pre-PR checklist:**
- [ ] All affected documentation updated
- [ ] `grep -r "removed-feature" docs/ scripts/ README.md` returns no stale references
- [ ] No broken links to deleted files
- [ ] `AGENTS.md` Stack section updated if dependencies changed
- [ ] Stale-reference scan: `grep -rn "skipUTs\|maria_db\|app_db\|Spring Boot 3" README.md docs/ STRUCTURE.md` — sin resultados fuera de docs marcados como legacy/históricos
- [ ] Tono homogéneo: las notas de docs y descripciones de PR usan tono neutro/informativo
  (procedimiento, no alarma); el formato de advertencia queda solo para avisos críticos de verdad
- [ ] Castellano de España natural: sin calcos del inglés ni latinismos ('vía', 'red de
  seguridad', 'sobrevivir a un merge'); idioma uniforme en todo el fichero

### Documentation Audit (migraciones de Spring Boot)

Tras cada migración de versión mayor/menor de Spring Boot, ejecutar una **revisión de
consistencia global** (no basta con actualizar solo lo que el cambio toca directamente):

1. `grep -rn "Spring Boot 3\|Boot 4\.0\|skipUTs\|maria_db\|app_db\|3306" README.md docs/ STRUCTURE.md AGENTS.md` — las referencias a versiones anteriores solo pueden quedar en docs históricos (`docs/migration/`, changelogs) o guías marcadas explícitamente como legacy
2. Verificar que los comandos documentados existen en el `pom.xml` (ej: flags como `-DskipUTs` pueden no existir; failsafe/surefire también honran `skipTests`)
3. Verificar que las salidas de ejemplo (nombres de contenedores, puertos, tablas de tags de imágenes) coinciden con `docker-compose.yml` y `scripts/`
4. Verificar que la tabla de tags de `docs/docker/DOCKER_IMAGES_GUIDE.md` refleja la versión de Boot actual

Lección aprendida (2026-09-13): las reglas per-tipo-de-cambio no detectan contenido stale
anterior a la regla; por eso cada migración requiere este audit completo.

## Tooling
- JUnit 5 + Mockito + AssertJ
- `@DataJpaTest`, `@WebMvcTest`, `@SpringBootTest` + Testcontainers
- SpotBugs config: `src/main/resources/spotbugs-exclude.xml`
- SonarQube: https://sonarcloud.io/project/overview?id=isidromerayo_TFG_UNIR-backend

## Known Vulnerabilities
Estado tras revisión de vulnerabilidades del 02/10/2026: **0 vulnerabilidades reales** en el classpath.
La revisión detectó 10 CVEs nuevos de Tomcat 11.0.25 (23/09/2026) que el escáner NVD no veía
(CPEs pendientes de enriquecimiento); remediados con el override a Tomcat **11.0.26**.
Informe: `docs/security/informe-vulnerabilidades-2026-10-02.md`.
Revisión del 15/10/2026: el escaneo detectó **CVE-2026-109344** y **CVE-2026-109345** (XSS en
**DOMPurify < 3.4.16**) en el webjar `swagger-ui` 5.32.14 que arrastra springdoc 3.1.1, cuyo bundle
empaqueta DOMPurify 3.4.13. Remedado con el override a `swagger-ui` **5.33.2**, que ya trae
DOMPurify 3.4.16. `CVE-2026-109344` es el mismo aviso que antes se documentaba como falso positivo
con el identificador `GHSA-p98j-92pf-mc4p`.
Revisión del 30/10/2026: el escaneo detectó **CVE-2026-116802** (LOW), **CVE-2026-116803** (HIGH) y
**CVE-2026-116804** (CRITICAL) en **DOMPurify 3.4.16**, que empaqueta el webjar `swagger-ui` 5.34.0
gestionado por springdoc 3.2.0. Remedado con el override a `swagger-ui` **5.34.1**, que trae
DOMPurify 3.4.17. En la misma revisión se retiraron los overrides de Tomcat 11.0.26 y Jackson 3.1.6:
Boot 4.1.2 ya gestiona **11.0.27** y **3.1.7**. Informe:
`docs/security/informe-vulnerabilidades-2026-10-30.md`.
Revisión del 30/11/2026: Spring publicó el **19/11/2026** una oleada de ~90 advisories (5 CRITICAL).
**Ninguno estaba ingerido aún en OSV (Maven) ni puntuado por NVD**, así que los gates de CI siguieron
en verde y la detección fue por triaje manual contra spring.io (ver Limitación abajo). Cubrimiento
tras el bump de parent a Boot **4.1.3** (Framework **7.0.11** + Security **7.1.3** + Jackson **3.1.8**):
**CVE-2026-59414** (CRITICAL, bypass por slash final en `EndpointRequest`/`PathRequest`, Boot 4.1.0–4.1.2
— no usamos esos helpers y el deny-by-default es fail-closed), **CVE-2026-59273** (RCE vía
`ELRequestMatcher`, Security 7.1.0–7.1.2 — sin uso), **CVE-2026-59389** (multipart smuggling,
Framework 7.0.0–7.0.10 — solo aplica a WebFlux con relay), **CVE-2026-59410** (open redirect en
`spring-boot-http-client` [4.1.0,4.1.3) — solo scope test) y Spring AI/LDAP (ausentes del classpath).
Con el bump se retiraron además los dos overrides provisionales de noviembre (`jackson-databind` 3.1.8
AIKIDO-2026-829966, absorbido por el BOM, y `spring-boot-security` 4.1.3 del PR #199).
Informe: `docs/security/informe-vulnerabilidades-2026-11-30.md`.
**Grype (SCA) — 30/11/2026**: el escaneo del JAR empaquetado detectó **Tomcat 11.0.27** con
**CVE-2026-116561** y **CVE-2026-118028** (CRITICAL) y 6 HIGH, corregidos en **11.0.29**. OSV y
Trivy no lo veían porque escanean `pom.xml`/transitivas declaradas, no el contenedor embebido
empaquetado. Remedado con `<tomcat.version>11.0.29</tomcat.version>` en `pom.xml`.
El único hallazgo restante, **CVE-2026-133325** (cluster TLS-PSK + TLS 1.3, no aplicable a este
despliegue; por entonces el fix 11.0.30 *not yet released*), se aceptó como excepción temporal en
`.grype.yaml` + `accepted-advisories.md` (`source: grype`). El script la expiró el **10/12/2026** al
aparecer **11.0.30** en Maven Central: override subido a **11.0.30** y excepción retirada.
Addendum 04-12-2026: el triaje completo del listado de Aikido dejó dos frentes más. **pgjdbc
42.7.14** (CVE-2026-134841/134842, HIGH) → override `<postgresql.version>42.7.15</postgresql.version>`.
**jaxb-core 4.0.9** (CVE-2026-92877, XXE): sin release parcheada (fix en `master` de
eclipse-ee4j/jaxb-ri, issue #2031) y OSV sin mapeo Maven del advisory — se acepta con entrada
`source: grype` que caduca cuando 4.0.10 aparezca en Maven Central; la app no parsea XML no
confiable. La "Generic API Key" de Aikido Secrets en `docker-compose.yml`/`podman-pod.sh` es
**falso positivo** (placeholders `${VAR:?…}` sin defaults, sin valores literales). El hallazgo de
Aikido Code sobre template injection en `release.yml`/`notify-monorepo.yml` se trata en
`security/harden-github-workflows`. Addendum en el informe del 30-11.
Addendum 15-12-2026: el recheck `accepted-advisories` del SCA programado falló porque **jaxb-core
4.0.9 (CVE-2026-92877) ya tenía parche**: jaxb-ri **4.0.10** (publicado 10-12) corrige también
CVE-2026-148633 (FastInfoset). Remedado con `<glassfish-jaxb.version>4.0.10</glassfish-jaxb.version>`
y excepción retirada del registro.
Revisión del 10/12/2026: el gate Grype del workflow Release (solo-fixed, `--fail-on high`) falló al
publicar 0.7.8 por **CVE-2026-136270** (HIGH) en `libc6/libc-bin 2.43-2ubuntu2.7`, arrastrado por la
imagen base `eclipse-temurin:21-jre` (digest fijado, aún sin reconstruir por upstream). Remedado como
en #220 (postgres): capa `apt-get update && apt-get upgrade -y` en el `Dockerfile` que aplica los
parches de Ubuntu en cada build sin fijar versiones. Verificado local: `libc6 2.43-2ubuntu2.8`, 0
HIGH/CRITICAL con fix en la imagen reconstruida.
Revisión del 16/12/2026: el cron SCA de imágenes publicadas falló sobre `latest` (publicadas el
10/12) por **GO-2026-7037/7038/7051/7052** (HIGH, fix Go 1.27.5) en `/usr/bin/pebble` (go1.27.3)
de `eclipse-temurin:21-jre` y **CVE-2026-150246** (HIGH, fix `shadow` 1:4.17.5) en `passwd`/
`login.defs` de `postgres-tfg`. Se actualizan los digests base fijados en ambos Dockerfiles
(`eclipse-temurin:21-jre@sha256:29a28010…`, `postgres:17@sha256:2c8b5bd9…`); en el backend se elimina
además `/usr/bin/pebble` (binario de Canonical no gestionado por dpkg y no usado en el contenedor,
aún compilado con Go 1.27.3 en la base). Publicadas el 16/12/2026 las imágenes
`spring-backend-tfg:0.7.10` y `postgres-tfg:1.4.1` (etiqueta heredada `1.5`), que además
incorporan el fix jaxb-ri 4.0.10 de #228.
OWASP scan ejecutado con `NVD_API_KEY` (secret configurado en GitHub, verificado en CI — PR #147).
Run OWASP scan periodically: `NVD_API_KEY=$NVD_API_KEY ./mvnw -Pdependency-check dependency-check:check`
(El workflow `owasp-dependency-check-maven.yml` ahora corre el escaneo NVD completo solo en schedule
semanal + dispatch; el escaneo rápido en PRs lo hace `sca.yml` sobre el SBOM del JAR.)
> **Requiere `NVD_API_KEY` en AMBOS almacenes de secretos**: el de Actions y el de **Dependabot**
> (Settings → Secrets and variables → Dependabot). Los PRs de Dependabot leen solo de su propio
> almacén, así que si la clave falta ahí el scan se omite (skipped) en lugar de fallar el build.
> **Resiliencia ante caídas de NVD**: el job se ejecuta con `-DfailOnError=false`, así que un `503`
> de NIST al actualizar los datos NVD no rompe el build; se genera y sube el informe con los datos
> cacheados y el log avisa (`Unable to update ... using local data instead`). En ese caso el informe
> puede estar incompleto y requiere revisión manual.
> **Limitación:** dependency-check solo detecta CVEs con CPEs en NVD; los avisos recientes tardan
> semanas en aparecer. Cada revisión requiere triaje manual contra los avisos de Apache/Spring.
> La oleada del 19/11/2026 (~90 advisories, 5 CRITICAL) confirmó que el retraso aplica **también a
> OSV/deps.dev para Maven**: los gates de OSV/Trivy siguieron en verde durante más de una semana.
> Hay que revisar `spring.io/security` tras cada publicación mensual de Spring (ciclo mensual desde
> 2026), no solo los informes de los escáneres.

Revisión del 18/12/2026: Spring publicó el **17/12/2026** su ciclo mensual de avisos. Bump del
parent a Boot **4.1.4** (18/12): Framework **7.0.12**, Security **7.1.4**, Jackson **3.1.9**,
Hibernate **7.4.18** y Data **2026.0.4**; el BOM de 4.1.4 ya gestiona **Tomcat 11.0.30** y
**pgjdbc 42.7.15**, por lo que se retiran ambos overrides de `pom.xml`. Se mantiene el override
`<glassfish-jaxb.version>4.0.10</glassfish-jaxb.version>`. Los avisos del lote de diciembre que
tocan módulos ausentes del classpath (Spring LDAP, Integration, Cloud Commons/Gateway/Config,
AI, Authorization Server) no aplican a este backend. Informe:
`docs/security/informe-vulnerabilidades-2026-12-18.md`. El SCA programado del 18/12 falló sobre la
imagen publicada `latest` (0.7.10) por paquetes **Ubuntu** (`login.defs`/`passwd` CVE-2026-150246
High; `coreutils` CVE-2026-56391 Medium y CVE-2025-5278 Low), no por Spring: el escaneo del JAR
(`grype-repository`) sigue con 0 hallazgos. La release 0.7.11 reconstruye la imagen con
`apt-get upgrade -y` para incorporar los parches de Ubuntu y se verifica con el SCA de la imagen.

Revisión del 23/12/2026: bump del parent a Boot **4.2.1** (#237): Framework **7.1.1**, Security
**7.2.1** y Data **2026.1.1**; Tomcat 11.0.30 y pgjdbc 42.7.15 siguen gestionados por el BOM. Boot
4.2.1 **sigue gestionando jaxb-ri 4.0.9**, por lo que el override `<glassfish-jaxb.version>` a
4.0.10 se mantiene. Incidente de proceso registrado: un `help:evaluate` ejecutado con el override
aún presente devolvió 4.0.10 (su propio valor) y llevó a retirar el override por error; el segundo
`help:evaluate` (ya sin override) devolvió 4.0.9 pero pasó desapercibido, y los escáneres de la CI
(Grype/OSV/Trivy/Snyk) **no detectaron** CVE-2026-92877 con 4.0.9. Lo detectó `dependency:tree`
antes del merge; de ahí la regla 9 (verificación de resolución efectiva tras tocar overrides).

### Security workflows y comandos

Un pipeline SCA unificado sobre el SBOM del JAR, más OWASP para el escaneo profundo:

- **`.github/workflows/sca.yml`** ("SCA (SBOM: Syft + Grype + OSV + Trivy)"): construye el JAR una vez,
  genera el SBOM CycloneDX con Syft (`backend-sbom`) y lo comparten **Grype**, **OSV Scanner** y
  **Trivy** en jobs independientes (cada uno con su gate duro en PRs + accepted-advisories recheck).
  Triggers: `push`/`pull_request`/`schedule` diario (`0 2 * * *`)/`workflow_dispatch`; el evento
  `release` solo ejecuta el job `release-sbom`. Trivy conserva además, en modo informativo, el escaneo
  de secretos (`fs --scanners secret`) y de misconfiguraciones (`config`).
  Escanear el SBOM evita que las herramientas resuelvan dependencias contra Maven Central (429).
- **`.github/workflows/codeql.yml`** ("CodeQL Advanced"): SAST con CodeQL de `java-kotlin`
  (`build-mode: manual`, `./mvnw -B -DskipTests package` con JDK 21) y `actions`
  (`build-mode: none`); `push`/`pull_request` a `main` + cron semanal `24 23 * * 3`; checks
  `Analyze (java-kotlin)` y `Analyze (actions)`. Inventario, triaje y dismissals:
  `docs/security/sast-codeql.md`.
- **`.github/workflows/owasp-dependency-check-maven.yml`**: escaneo profundo con OWASP Dependency-Check
  (NVD). Solo `schedule` semanal (`0 3 * * 0`) + `workflow_dispatch`, para no bloquear PRs ni tardar
  en cada push.
- Local: `./scripts/security-check.sh` (build + SBOM + OSV Scanner + Trivy + Grype si están instalados +
  accepted recheck); `./scripts/check-accepted-advisories.sh` (revisión de advisories aceptados).

### Dependency-Check False Positives (Boot 4.1.2 — escaneo 2026-10-30)
These entries are flagged by the CPE matcher but do **not** affect the project:
- **CVE-2026-47849, CVE-2026-47850** on `spring-boot-data-rest-4.1.2.jar` — el CPE matcher matchea el módulo de Boot (4.1.2) contra rangos de "Spring Data REST". La librería real (`spring-data-rest-webmvc/core` **5.1.2**, gestionada por Boot 4.1.2) es la versión corregida (fix OSS en 5.1.1).
- **CVE-2022-31691** on `spring-boot-devtools-4.1.2.jar` — el CVE afecta a las extensiones de IDE (Spring Tools 4 / VSCode), no a devtools. Además es dev-only y se excluye del jar empaquetado.

### Advisories aceptados (sin parche upstream)
Regla: un CVE sin versión parcheada publicada sólo puede "aceptarse" con una entrada en
`docs/security/accepted-advisories.md` (motivo, alcance y ruta de dependencia). Se revisa en cada
iteración con `./scripts/check-accepted-advisories.sh` (paso *Accepted advisories recheck* de
`owasp-dependency-check-maven.yml`): consulta OSV —o Maven Central para las entradas `source: grype`,
que OSV aún no indexa— y **falla** en cuanto aparezca una versión
parcheada para el paquete Maven afectado; entonces se sube la dependencia (o el override de Boot) y
se borra la entrada. No confundir con los falsos positivos de CPE de arriba: ahí no hay nada que
parchear.
Estado actual: **0 advisories aceptados**. (CVE-2026-92877 salió del registro el 15/12/2026 al
publicarse jaxb-ri 4.0.10; CVE-2026-133325 salió el 10/12/2026 al publicarse Tomcat 11.0.30.)

## Skills
Repositorio: `springboot-tdd`, `springboot-security`, `springboot-patterns`, `java-spring-development`, `xp-tdd-practices`, `testing-standards`, `action-tdd`, `task-validate`, `task-testing-review`
Globales (`~/.agents/skills`): `codely-git-conventional_commit` (commits), `codely-doc-create`, `codely-plan-create-gitlab`, `codely-plan_phase-implement-gitlab`, `find-skills`

---
**Updated:** 2026-12-23

## SCA (SBOM unificado: Syft + Grype + OSV + Trivy)

- `sca.yml` construye el JAR, genera el SBOM CycloneDX con Syft y lo comparte entre Grype, OSV Scanner
  y Trivy: un único inventario y ningún escáner resuelve dependencias contra Maven Central (429).
  `CRITICAL`/`HIGH` con parche bloquean en Grype y Trivy; OSV mantiene su gate duro. Cron diario
  (`0 2 * * *`) del repositorio y de las imágenes publicadas.
- `./scripts/security-check.sh` replica el flujo en local (build + SBOM + los tres scanners).
- Versiones en `.sca-tools.env` (Syft/Grype); `OSV_VERSION` (hoy `2.8.0`) y `TRIVY_VERSION` viven
  en el `.security-tools.env` del monorepo y los workflows las reflejan; `scripts/sca-audit.sh`
  falla ante deriva. Imágenes base fijadas por digest y renovadas por Dependabot (`docker`).
- SAST con CodeQL sobre `java-kotlin` y `actions` (`docs/security/sast-codeql.md`).
- Excepciones en `.grype.yaml`, siempre registradas en `docs/security/accepted-advisories.md`.
- Detalle: `docs/security/sca-tooling.md`.
