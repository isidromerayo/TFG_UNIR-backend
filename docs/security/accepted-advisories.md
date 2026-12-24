# 📌 Advisories aceptados (sin parche upstream)

**Regla**: un CVE sólo se "acepta" cuando **no existe** versión parcheada publicada. Se registra aquí
y se **vuelve a revisar en cada iteración** (cualquier PR que toque dependencias y el workflow
`owasp-dependency-check-maven.yml`). En cuanto haya parche, se sube la dependencia (o el override de
Spring Boot) y se retira el silencio **en la misma PR**.

**Chequeo automático**: `./scripts/check-accepted-advisories.sh` (paso *Accepted advisories recheck*
de `owasp-dependency-check-maven.yml`). Consulta OSV por cada entrada y **falla** si ya existe una
versión parcheada para el paquete Maven afectado, o si el advisory ya no aplica a la versión
registrada.

**No confundir con los falsos positivos de CPE** (ver `AGENTS.md` → *Dependency-Check False
Positives*): ahí no hay nada que parchear porque el CPE matcher se equivoca de artefacto.

**Excepciones de Grype**: los `ignore` de `.grype.yaml` también son silencios. Cada regla debe
registrarse aquí con el mismo `vulnerability` como `id`; `./scripts/check-accepted-advisories.sh`
falla si una regla de `.grype.yaml` no tiene entrada en el registro.

**Excepciones de OSV Scanner**: los `[[IgnoredVulns]]` de `osv-scanner.toml` son silencios del
mismo tipo. Cada `id` debe tener su entrada en el registro; el mismo script falla si falta.

## Cómo se acepta (checklist)

1. Comprobar que es *unfixable*: dependency-check/OSV no ofrecen versión parcheada y la última
   publicada sigue afectada.
2. Documentar el motivo y el alcance en `AGENTS.md` → *Known Vulnerabilities*, sin ocultar el CVE.
3. Añadir la entrada al bloque JSON de abajo con la ruta de dependencia completa.
4. Registrar la decisión en `docs/security/informe-vulnerabilidades-<fecha>.md`.

## Cómo se revisa (cada iteración)

```bash
./scripts/check-accepted-advisories.sh
```

- ✅ Si sigue sin parche: nada que hacer.
- ❌ Si ya hay parche, o si ya no aplica a la versión registrada: subir la dependencia, retirar el
  silencio y **borrar la entrada de este registro**.

## Registro

```json accepted-advisories
{
  "ecosystem": "Maven",
  "advisories": [
    {
      "id": "GHSA-j78m-9g88-c867",
      "package": "io.jsonwebtoken:jjwt-impl",
      "version": "0.13.0",
      "route": "dependencia directa de pom.xml (io.jsonwebtoken:jjwt-impl, runtime)",
      "source": "osv"
    }
  ]
}
```

Estado a 2026-12-24: **1 advisory aceptado**.

1. **GHSA-j78m-9g88-c867** / CVE-2026-142242 (`jjwt-impl` 0.13.0, HIGH — agotamiento de
   memoria por descompresión JWE sin límite en `DefaultJwtParser`): **no hay versión parcheada
   publicada** — 0.13.0 (20-08-2025) es la última de Maven Central y el advisory afecta a todas
   las versiones hasta ella; en `jwtk/jjwt` no hay fix en `master` tras la publicación del
   02-12-2026. Detectado por OSV Scanner en el SCA programado `51544134710` (24-12-2026); Grype y
   Trivy no bloquean porque sólo consideran hallazgos con parche. Alcance: la aplicación **sólo
   valida JWS HS256 con `parseSignedClaims`** (`TokenService.leerToken`), nunca procesa JWE ni
   descomprime payloads; el camino vulnerable (JWE comprimido DEF/GZIP que requiere la clave
   pública del destinatario) no es alcanzable. Excepción en `osv-scanner.toml`; el recheck falla
   en cuanto se publique una versión con fix.

Historial de retiradas:
- **CVE-2026-92877** (`jaxb-core` 4.0.9, HIGH — XXE en los *factory methods* de JAXB,
  AIKIDO-2026-894615): aceptado el 2026-12-10 (`source: grype`, `fixedVersion: 4.0.10`).
  Retirado el **2026-12-15** al publicarse **jaxb-ri 4.0.10** (2026-12-10, que también corrige
  CVE-2026-148633 en FastInfoset): override `<glassfish-jaxb.version>4.0.10</glassfish-jaxb.version>`
  en `pom.xml`. Lo detectó el recheck `accepted-advisories` del SCA programado del 2026-12-15.
- **CVE-2026-133325** (`tomcat-embed-core` 11.0.29): retirado el 2026-12-10 al publicarse
  Tomcat 11.0.30 (`<tomcat.version>`).

El classpath no tiene vulnerabilidades reales pendientes; el único advisory aceptado es
`GHSA-j78m-9g88-c867` (sin parche upstream, camino no alcanzable en este backend). Últimas
revisiones: `docs/security/informe-vulnerabilidades-2026-12-24.md` y
`informe-vulnerabilidades-2026-11-30.md`.
