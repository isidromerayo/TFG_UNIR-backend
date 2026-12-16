# Informe de vulnerabilidades — 30/11/2026

## Contexto: la oleada de Spring del 19/11/2026

El 19 de noviembre de 2026 Spring publicó **~90 advisories de seguridad** (5 CRITICAL, 24 HIGH,
49 MEDIUM, 12 LOW) en 21 proyectos del ecosistema, iniciando su nuevo ciclo mensual de releases de
seguridad. Es el mayor lote coordinado hasta la fecha.

**Problema de detección**: en la fecha de este informe, ninguno de esos advisories estaba aún
ingerido en **OSV para el ecosistema Maven** (consulta `/v1/query` devuelve vacío para
`spring-security-web` 7.1.2, `spring-boot` 4.1.2, etc.) ni puntuado en **NVD** (sin CPEs
enriquecidos). Por eso los gates de CI (`security-osv.yml`, `security-trivy.yml`) y
`dependency-check` siguieron **en verde** pese a tener 5 CVEs críticos en rangos que afectaban al
proyecto. La detección efectiva fue **manual contra `spring.io/security`**.

Lección incorporada a `AGENTS.md` (sección Known Vulnerabilities): tras cada publicación mensual de
Spring hay que revisar sus advisories directamente, sin esperar a que los escáneres los reflejen.

## Estado previo del proyecto (main, antes del bump)

- Spring Boot **4.1.2** (parent) → Spring Framework **7.0.10**, Spring Security **7.1.2**,
  Tomcat **11.0.27**, Jackson **3.1.7**
- Overrides provisionales de la misma semana (aikido-autofix, PR #199):
  `tools.jackson.core:jackson-databind` **3.1.8** (AIKIDO-2026-829966, CRITICAL) y
  `org.springframework.boot:spring-boot-security` **4.1.3** (AIKIDO-2026-797469/787074)

## Triaje de los 5 CRITICAL y HIGH/MEDIUM relevantes

| CVE | Proyecto/rango | Fix OSS | Aplicabilidad aquí |
|---|---|---|---|
| CVE-2026-59414 | Boot 2.7.35–**4.1.2**; bypass de matchers `EndpointRequest`/`PathRequest` por slash final (normalización de path) | **4.1.3** | No usamos `EndpointRequest`/`PathRequest` y la cadena es deny-by-default con `anyRequest().authenticated()` → **fail-closed**. Aun así quedaba dentro del rango afectado |
| CVE-2026-59273 | Security 5.7–**7.1.2**; RCE vía `ELRequestMatcher` (SpEL con contexto sin restricciones, data binding de input no confiable) | **7.1.3** | Sin uso de `ELRequestMatcher` ni matching por expresiones → **no explotable**, pero dentro del rango |
| CVE-2026-59411 | Boot 3.5–4.1; la auto-config de Cloud Foundry desactiva la seguridad por defecto del servlet | 4.1.3 | **No aplica**: despliegue en Docker/Coolify/Render con configuración de seguridad propia |
| CVE-2026-59417 | Spring AI (cache semántica Redis multi-tenant) | — | **Ausente** del classpath |
| CVE-2026-59367 | Spring LDAP `EmbeddedLdapServer` | — | **Ausente** del classpath |
| CVE-2026-59410 | `spring-boot-http-client` [4.1.0, **4.1.3**); open redirect | **4.1.3** | Presente solo en **scope test** (slices de restclient); fuera del artefacto de producción |
| CVE-2026-59389 | Framework 5.3–**7.0.10**; smuggling de partes multipart | **7.0.11** | Requiere WebFlux + relay multipart; la app es servlet MVC sin endpoints multipart → **no aplica** por diseño |
| CVE-2026-59373 | Boot/Jedis: auto-config SSL sin hostname verification | 4.1.3 | Sin Redis/Jedis en el classpath → **no aplica** |
| CVE-2026-59313 | Framework SSE (functional web framework) | 7.0.11 | No usamos el functional web framework ni SSE → **no aplica** |

## Remediación

Bump del parent `spring-boot-starter-parent` **4.1.2 → 4.1.3**. Con ello:

- Framework **7.0.10 → 7.0.11**, Security **7.1.2 → 7.1.3**, Jackson **3.1.7 → 3.1.8**
  (jackson-bom 2.21.8), Tomcat sigue en **11.0.27** — todo gestionado por el BOM.
- Se **retiran los dos overrides provisionales** de noviembre (`jackson-databind` 3.1.8 y
  `spring-boot-security` 4.1.3), absorbidos por la línea 4.1.x corregida. Se mantiene el override
  de `swagger-ui` **5.34.1** (DOMPurify 3.4.17, no gestionado por Boot).
- Fix adicional en el mismo branch: `CorsConfig` copia defensiva del array de orígenes, que
  rompía `spotbugs:check` (EI_EXPOSE_REP2) desde PR #190 — fallo latente en `main` porque CI no
  ejecuta SpotBugs.

### Verificación

```bash
./mvnw clean test                       # 76 tests, 0 fallos
./mvnw compile spotbugs:check           # 0 bugs
./mvnw -Pintegration-tests verify       # 49 IT, 0 fallos (incl. OpenApiDocumentationIT)
./mvnw dependency:list | grep -E "spring-boot:jar|spring-core|spring-security-web"
# org.springframework.boot:spring-boot:jar:4.1.3
# org.springframework:spring-core:jar:7.0.11
# org.springframework.security:spring-security-web:jar:7.1.3
```

### Post-release pendiente

Este fix llega al registro Docker Hub (`spring-backend-tfg`) con la release **0.7.7**; hasta su
publicación, las imágenes `0.7.6`/`latest` contienen Boot 4.1.2 (CVEs del rango afectado, sin
explotabilidad conocida dada la configuración, ver triaje).

### Hallazgo posterior: Tomcat 11.0.27 (Grype sobre el JAR)

El gate SCA (`sca.yml`, Grype sobre `target/backend.jar`) detectó que Boot 4.1.3 mantiene
**Tomcat 11.0.27**, afectado por **CVE-2026-116561** y **CVE-2026-118028** (CRITICAL) y 6 HIGH,
corregidos en **11.0.29**. OSV y Trivy no lo veían porque escanean `pom.xml`/transitivas declaradas,
no el contenedor embebido empaquetado.

Remediado con `<tomcat.version>11.0.29</tomcat.version>` en `pom.xml`. Verificación:
`./mvnw help:evaluate -Dexpression=tomcat.version -DforceStdout` → `11.0.29`.

Tras el pin queda **CVE-2026-133325** (cluster Tomcat con TLS-PSK + TLS 1.3), cuyo fix 11.0.30
Apache marca como *“not yet released”* y Maven Central devuelve 404. No aplica a este despliegue (sin
clustering ni TLS-PSK). Se acepta como excepción auditable en `.grype.yaml` +
`accepted-advisories.md` (`source: grype`); el script comprueba Maven Central y fallará solo cuando
11.0.30 se publique.

## Addendum 2026-12-04 — issues Aikido no cubiertos por el bump

Revisando el detalle de los issues que Aikido listó para este repo (semana del 30-11), el bump
4.1.3 cubrió también —de serie, vía su BOM— **spring-hateoas** (CVE-2026-59376, `PropertyUtils` →
3.1.4), **spring-data-rest-core** (bypass de autorización → 5.1.3, data BOM 2026.0.3),
**json-smart** (interpretation conflict → 2.6.1, scope test) y el bypass de encoding en
**spring-beans** (Framework 7.0.11). Quedaban tres frentes:

### 1. pgjdbc 42.7.14 → 42.7.15 (HIGH, cerrado en este PR)

**CVE-2026-134841** y **CVE-2026-134842**: el escape-parser JDBC de pgjdbc malinterpreta texto
entrecomillado (un `}` dentro de un literal cierra un escape JDBC); con `preferQueryMode=simple`
un valor de parámetro puede acabar ejecutándose como SQL. Fix publicado el 23-11-2026 en
**42.7.15**, que Boot 4.1.3 aún no gestiona → override `<postgresql.version>42.7.15</postgresql.version>`.

Aplicabilidad: **no explotable aquí** (HikariCP/JPA usan el modo extendido por defecto y no hay
concatenación de SQL con input de usuario), pero existía versión parcheada → la regla del repo es
subir, no aceptar.

### 2. jaxb-core 4.0.9, XXE (HIGH) — resuelto el 2026-12-15

**CVE-2026-92877** (AIKIDO-2026-894615): los *factory methods* de JAXB confiaban solo en
`FEATURE_SECURE_PROCESSING` contra XXE. En la fecha de este informe **no había release parcheada**:
4.0.9 era la última de la línea 4.0.x y el fix vivía en `master` de eclipse-ee4j/jaxb-ri
(eclipse-ee4j/jaxb-ri#2031); por eso se aceptó con `source: grype` en `accepted-advisories.md`.

**Addendum 2026-12-15**: jaxb-ri publicó **4.0.10** el 2026-12-10 (Maven Central), con el fix de
CVE-2026-92877 (backport de eclipse-ee4j/jaxb-ri#2013) y de **CVE-2026-148633** (FastInfoset, no
usado aquí). El recheck `accepted-advisories` del SCA programado del 15-12 falló (comportamiento
esperado) y se remedó con `<glassfish-jaxb.version>4.0.10</glassfish-jaxb.version>` en `pom.xml`
(propiedad gestionada por Boot 4.1.3, que fijaba 4.0.9), retirando la entrada del registro.

### 3. Falsos positivos de Aikido Secrets (sin cambio)

"Generic API Key" en `docker-compose.yml` y `scripts/podman-pod.sh`: el detector casó con los
placeholders `${POSTGRES_PASSWORD:?…}` / `${JWT_SECRET:?…}` y con la mención documental a
`NVD_API_KEY` — no hay valores literales (regla: sin defaults de secretos, verificado por
`SecretsConfigurationTest`). Marcar como FP en Aikido Vault.

### 4. Template injection en workflows (pendiente, PR `security/harden-github-workflows`)

Aikido Code marcó CRITICAL la interpolación directa de `${{ inputs.* }}` (release.yml) y de
`github.event.head_commit.message` (notify-monorepo.yml) dentro de bloques `run:`. Se trata en su
propia rama; `deploy.yml` y `db-image.yml` ya usaban el patrón `env:`.

## Estado final

**0 vulnerabilidades explotables** en el classpath tras el bump. Los advisories del 19/11 quedan
cubiertos de serie por las versiones gestionadas por Boot 4.1.3. Revisar nuevamente cuando NVD u
OSV ingieran los CVE-2026-59xxx para que los gates de CI los reporten por sí solos.

---
**Informe**: 2026-11-30 — previo: `informe-vulnerabilidades-2026-10-30.md`

## Addendum 2026-12-10 — Tomcat 11.0.30 y refresco de la imagen de PostgreSQL

El cron de `sca.yml` del 2026-12-09 (run #48) puso en rojo tres jobs, ninguno por una dependencia
nueva del classpath:

1. **`Accepted advisories recheck`** (jobs OSV y Trivy): `CVE-2026-133325`
   (`tomcat-embed-core` 11.0.29) ya tenía parche publicado en Maven Central → **11.0.30**. Se sube
   el override `<tomcat.version>` a **11.0.30** y se retiran la entrada de
   `accepted-advisories.md` y el `ignore` de `.grype.yaml` (queda en `ignore: []`). El registro
   vuelve a **1 advisory aceptado** (CVE-2026-92877, sigue sin release `4.0.10`: 404 en Maven
   Central).
2. **`Imagen publicada (postgres-tfg)`** (Grype, `only-fixed: true`): la imagen `postgres-tfg:latest`
   publicada arrastra **libc6 2.41-12+deb13u5** (Debian 13.8) con 2 HIGH — CVE-2026-84243 y
   CVE-2026-136270 — y 8 MEDIUM/LOW, todos con fix en **2.41-12+deb13u6**. No es código del
   proyecto: la imagen quedó desactualizada respecto a `trixie-security`. `Dockerfile-db-postgresql`
   ya aplica `apt-get update && apt-get upgrade`, así que basta **reconstruir y republicar**
   (`db-image.yml`, `workflow_dispatch`) para que el gate vuelva a pasar.

Verificación local: `./scripts/check-accepted-advisories.sh` y build del JAR con el SBOM
(`./scripts/security-check.sh`) antes de abrir la PR.
