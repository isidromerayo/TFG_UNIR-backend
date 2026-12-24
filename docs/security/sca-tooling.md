# SCA: SBOM unificado (Syft + Grype + OSV + Trivy)

## Versiones

`.sca-tools.env` es la **fuente única** de `SYFT_VERSION` y `GRYPE_VERSION`. Los workflows
`sca.yml`, `release.yml` y `db-image.yml` la cargan tras el checkout con
`cat .sca-tools.env >> "$GITHUB_ENV"` y la pasan como `syft-version`/`grype-version` (no se fijan
literales en los workflows); `scripts/security-check.sh` comprueba que las versiones locales
coinciden y **falla** si no, porque el veredicto dejaría de ser comparable con CI.

La versión de OSV Scanner se declara una sola vez en `OSV_VERSION` del `.security-tools.env` del
monorepo (hoy `2.8.0`): los workflows de los cuatro repositorios fijan `osv-scanner-action` con
`# v2.8.0` y las pistas locales de `scripts/security-check.sh` usan la misma versión.
`scripts/sca-audit.sh` del monorepo falla ante cualquier deriva entre esos pines y `OSV_VERSION`.

## Imágenes base fijadas

`Dockerfile` y `Dockerfile-db-postgresql` usan `FROM imagen:<versión>@sha256:<digest>`.
`.github/dependabot.yml` declara el ecosistema `docker`, que abre un PR semanal cuando se publica
una nueva versión o digest. No se usan etiquetas mutables.

## SBOM

`sca.yml` genera con Syft un SBOM CycloneDX JSON desde `target/backend.jar` (incluye las transitivas
realmente empaquetadas; escanear sólo `pom.xml` dejaría fuera Tomcat, Jackson, etc.) y lo publica como
artefacto de CI `backend-sbom` (retención 30 días). **Los tres scanners de repositorio consumen ese
mismo SBOM**:

- Grype (`sbom: backend-sbom.cdx.json`);
- OSV Scanner (`-L backend-sbom.cdx.json`), que sólo consulta `api.osv.dev`;
- Trivy (`scan-type: sbom`).

Así ningún escáner resuelve la cadena de POMs contra Maven Central, que puede responder `429`
(Sonatype endureció los límites en mayo de 2026) y dejar el check en rojo sin hallazgo real.

El SBOM también viaja como asset del GitHub Release (job `release-sbom`) y el de las imágenes
`spring-backend-tfg-image-sbom.cdx.json` (gate de release), `postgres-tfg-image-sbom.cdx.json`
(`db-image.yml`) y `<imagen>-image-sbom.cdx.json` en el cron de imágenes publicadas; en los tres
casos se genera con Syft desde la imagen etiquetada.

## Gate

- **Grype**: `severity-cutoff: high`, `only-fixed: true` y `fail-build: true`; falla con
  `CRITICAL`/`HIGH` que tengan parche. Genera además un informe completo (`grype-all.json`) con los
  hallazgos sin parche, que no bloquean pero quedan sujetos al registro de excepciones.
- **Trivy**: `CRITICAL,HIGH`, `ignore-unfixed` y `exit-code: 1` sobre el SBOM. Además, en modo
  informativo, `fs --scanners secret` (paridad con el antiguo `trivy fs`, que escaneaba
  vulnerabilidades **y secretos** por defecto; se ejecuta con `--offline-scan` para que el parser de
  `pom.xml` no resuelva dependencias contra Maven Central) y `config` (misconfiguraciones, cobertura
  nueva).
- **OSV Scanner**: gate duro sobre el SBOM (cualquier vulnerabilidad no aceptada bloquea, tenga o
  no parche). Las excepciones auditadas viven en `osv-scanner.toml` y se pasan con
  `--config=osv-scanner.toml`; el recheck de advisories aceptados se ejecuta en los tres jobs.

Frontera con el resto del SCA:

| Superficie | Herramienta |
|---|---|
| Dependencias empaquetadas en el JAR (inventario único) | Grype + OSV Scanner + Trivy (sobre el mismo SBOM) |
| Dependencias `test`/`provided` (no entran en el JAR) | OWASP Dependency-Check (barrido semanal) |
| Imágenes publicadas y procedencia | Syft + Grype |
| Código propio (Java y workflows de GitHub Actions) | CodeQL (`java-kotlin` + `actions`), ver `sast-codeql.md` |

Diferencia declarada: al escanear el SBOM del JAR, los tres gates cubren sólo dependencias *runtime*.
Hasta 2026-12-05 OSV y Trivy analizaban `pom.xml` e incluían scopes `test`/`provided`; esa cobertura
queda en el barrido semanal de OWASP y no en el gate de PR.

## SAST (CodeQL)

`.github/workflows/codeql.yml` analiza `java-kotlin` (`build-mode: manual`, JDK 21 +
`./mvnw -B -DskipTests package`) y `actions` (`build-mode: none`), con `cron` semanal igual al de
los frontends (`24 23 * * 3`). Resultados en *Code scanning* con categorías `/language:java-kotlin`
y `/language:actions`; checks `Analyze (java-kotlin)` y `Analyze (actions)`. Inventario, triaje y
dismissals: `docs/security/sast-codeql.md`.

## Vigilancia diaria

El cron `0 2 * * *` ejecuta el SCA del repositorio y escanea las imágenes ya publicadas
`isidromerayo/spring-backend-tfg:latest` y `isidromerayo/postgres-tfg:latest`, y falla si aparece un
`CRITICAL`/`HIGH` con parche posterior al release.

## Uso local

```bash
./scripts/security-check.sh

# Equivalente directo (construye el JAR y genera el SBOM que comparten los tres scanners):
./mvnw -B package -DskipTests
syft file:target/backend.jar -o cyclonedx-json > sbom.cdx.json
osv-scanner scan source -L sbom.cdx.json --config=osv-scanner.toml
trivy sbom --offline-scan --scanners vuln --severity CRITICAL,HIGH --ignore-unfixed sbom.cdx.json
trivy fs --scanners secret --offline-scan .
grype sbom:sbom.cdx.json --config .grype.yaml --only-fixed --fail-on high
```

Las excepciones viven en `.grype.yaml` (Grype) y `osv-scanner.toml` (OSV Scanner) y **siempre** se
registran en `docs/security/accepted-advisories.md`; `scripts/check-accepted-advisories.sh` falla
si falta la entrada o si ya existe parche.

Las excepciones que OSV todavía no conoce se marcan con `"source": "grype"`, `"mavenGroup"` y
`"fixedVersion"`. En ese caso el script no consulta OSV: comprueba si la versión parcheada ya está
publicada en Maven Central y **falla en cuanto aparece**, obligando a retirar el `ignore` y subir la
dependencia.
