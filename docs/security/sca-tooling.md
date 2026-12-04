# SCA: Syft + Grype

## Versiones

`.sca-tools.env` es la **fuente única** de `SYFT_VERSION` y `GRYPE_VERSION`. Los workflows
`sca.yml`, `release.yml` y `db-image.yml` la cargan tras el checkout con
`cat .sca-tools.env >> "$GITHUB_ENV"` y la pasan como `syft-version`/`grype-version` (no se fijan
literales en los workflows); `scripts/security-check.sh` comprueba que las versiones locales
coinciden y **falla** si no, porque el veredicto dejaría de ser comparable con CI.

## Imágenes base fijadas

`Dockerfile` y `Dockerfile-db-postgresql` usan `FROM imagen:<versión>@sha256:<digest>`.
`.github/dependabot.yml` declara el ecosistema `docker`, que abre un PR semanal cuando se publica
una nueva versión o digest. No se usan etiquetas mutables.

## SBOM

`sca.yml` genera con Syft un SBOM CycloneDX JSON desde `target/backend.jar` (incluye las transitivas
realmente empaquetadas; escanear sólo `pom.xml` dejaría fuera Tomcat, Jackson, etc.):

- artefacto de CI `backend-sbom.cdx.json`, retención 30 días;
- asset del GitHub Release (job `release-sbom`);
- SBOM de las imágenes `spring-backend-tfg-image-sbom.cdx.json` (gate de release),
  `postgres-tfg-image-sbom.cdx.json` (`db-image.yml`) y `<imagen>-image-sbom.cdx.json` en el cron
  de imágenes publicadas; en los tres casos se genera con Syft desde la imagen etiquetada.

## Gate

Grype escanea con `severity-cutoff: high`, `only-fixed: true` y `fail-build: true`: falla con
`CRITICAL`/`HIGH` que tengan parche. Las vulnerabilidades sin parche no bloquean: `sca.yml` genera
además un informe completo (`grype-all.json`) que las publica en el resumen del job y las deja
sujetas al registro de excepciones.

Frontera con el resto del SCA:

| Superficie | Herramienta |
|---|---|
| Dependencias declaradas del repo | OSV Scanner + Trivy `fs` + OWASP Dependency-Check (sin cambios) |
| Imágenes publicadas y procedencia | Syft + Grype (nuevo) |

No se escanea la misma superficie con dos herramientas.

## Vigilancia diaria

El cron `0 4 * * *` escanea las imágenes ya publicadas `isidromerayo/spring-backend-tfg:latest` y
`isidromerayo/postgres-tfg:latest`, y falla si aparece un `CRITICAL`/`HIGH` con parche posterior al
release.

## Uso local

```bash
./scripts/security-check.sh

# Equivalente directo (requiere el JAR construido):
./mvnw -B package -DskipTests
syft file:target/backend.jar -o cyclonedx-json > sbom.cdx.json
grype sbom:sbom.cdx.json --config .grype.yaml --only-fixed --fail-on high
```

Las excepciones viven en `.grype.yaml` y **siempre** se registran en
`docs/security/accepted-advisories.md`; `scripts/check-accepted-advisories.sh` falla si falta la
entrada o si ya existe parche.

Las excepciones que OSV todavía no conoce se marcan con `"source": "grype"`, `"mavenGroup"` y
`"fixedVersion"`. En ese caso el script no consulta OSV: comprueba si la versión parcheada ya está
publicada en Maven Central y **falla en cuanto aparece**, obligando a retirar el `ignore` y subir la
dependencia.
