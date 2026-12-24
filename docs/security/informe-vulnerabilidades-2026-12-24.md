# Informe de vulnerabilidades — 24/12/2026

## Contexto: fallo del SCA programado (`51544134710`)

El run programado `SCA (SBOM: Syft + Grype + OSV + Trivy)` del 24/12/2026 (`51544134710`,
commit `7e1a2a7` de `main`) terminó con el job **OSV Scanner (SBOM)** en rojo. El resto de jobs
(SBOM, Grype, Trivy, imágenes publicadas) quedaron en verde.

Hallazgo único del informe `osv-report.json`:

| Severidad | ID | Paquete | Versión | Fix disponible |
|---|---|---|---|---|
| HIGH (8.2) | GHSA-j78m-9g88-c867 / CVE-2026-142242 | `io.jsonwebtoken:jjwt-impl` | 0.13.0 | ninguno |

El advisory se publicó el 02-12-2026 y GitHub lo revisó el 23-12-2026; por eso los runs
anteriores (último en verde: `51435686357`, 23-12 20:53Z) no lo mostraban.

## Triaje

- **Sin parche upstream**: `jjwt` 0.13.0 (20-08-2025) es la última versión publicada en Maven
  Central y el advisory declara afectadas todas las versiones hasta ella (`last_affected:
  0.13.0`). El repositorio `jwtk/jjwt` no tiene commits posteriores con un fix.
- **Descripción**: descompresión sin límite de JWE (DEF/GZIP) en `DefaultJwtParser`; un atacante
  que conozca la clave pública del destinatario puede enviar un JWE muy comprimido que agota la
  memoria (`OutOfMemoryError`, denegación de servicio).
- **Alcance real en este backend**: `TokenService.leerToken` sólo llama a
  `parser.parseSignedClaims(...)` sobre JWS HS256 firmados con el secreto compartido (y
  `JwtAuthenticationFilter` sólo lee la cabecera `Authorization: Bearer`). La aplicación no
  emite ni acepta JWE cifrados ni descomprime payloads, así que el camino vulnerable no es
  alcanzable.
- **Por qué sólo falló OSV**: Grype (`only-fixed: true`) y Trivy (`ignore-unfixed: true`) no
  bloquean hallazgos sin parche; OSV Scanner no tiene filtro de "sólo fijables" y carecía de
  mecanismo de excepción auditada.

## Remediación

Se registra el advisory como aceptado (sin parche upstream) siguiendo la política del proyecto y
se añade el mecanismo de excepción auditada para OSV Scanner:

- `osv-scanner.toml`: `[[IgnoredVulns]]` para `GHSA-j78m-9g88-c867` con motivo y alcance.
- `.github/workflows/sca.yml`: `--config=osv-scanner.toml` en `scan-args` de OSV Scanner.
- `scripts/check-accepted-advisories.sh`: valida que toda regla de `osv-scanner.toml` tenga su
  entrada en `docs/security/accepted-advisories.md` (mismo criterio que `.grype.yaml`).
- `scripts/security-check.sh`: usa el mismo `--config=osv-scanner.toml` en local.
- `docs/security/accepted-advisories.md`: entrada `GHSA-j78m-9g88-c867` con ruta y análisis de
  alcance.
- `docs/security/sca-tooling.md` y `AGENTS.md`: documentación actualizada.

La excepción caduca automáticamente: `./scripts/check-accepted-advisories.sh` consulta OSV por
el id y falla en cuanto exista una versión parcheada; y la consistencia OSV/registro falla si se
añade un ignore sin registrar.

## Verificación

- `osv-scanner scan source -L <sbom> --config=osv-scanner.toml --format=json` sobre el SBOM del
  run: 1 vulnerabilidad filtrada, exit 0, `results: []`.
- `./scripts/check-accepted-advisories.sh`: 1 advisory aceptado, sigue sin parche, OK.
- Sin cambios en `pom.xml`, por lo que el classpath no cambia.

## Estado

- Classpath Maven: 0 vulnerabilidades reales pendientes; **1 advisory aceptado**
  (`GHSA-j78m-9g88-c867`, sin fix upstream).
