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
      "id": "CVE-2026-133325",
      "package": "tomcat-embed-core",
      "version": "11.0.29",
      "route": "org.apache.tomcat.embed:tomcat-embed-core (spring-boot-starter-tomcat)",
      "source": "grype",
      "mavenGroup": "org.apache.tomcat.embed",
      "fixedVersion": "11.0.30"
    },
    {
      "id": "CVE-2026-92877",
      "package": "jaxb-core",
      "version": "4.0.9",
      "route": "org.springframework.boot:spring-boot-starter-data-jpa → org.hibernate.orm:hibernate-core → org.glassfish.jaxb:jaxb-runtime → org.glassfish.jaxb:jaxb-core",
      "source": "grype",
      "mavenGroup": "org.glassfish.jaxb",
      "fixedVersion": "4.0.10"
    }
  ]
}
```

Estado a 2026-12-04: **2 advisories aceptados**.

1. **CVE-2026-133325** (Tomcat, arriba): cluster TLS-PSK + TLS 1.3, no aplicable a este
   despliegue; fix 11.0.30 sin publicar.
2. **CVE-2026-92877** (`jaxb-core` 4.0.9, HIGH — XXE en los *factory methods* de JAXB,
   `FEATURE_SECURE_PROCESSING` insuficiente en ciertos JAXP; Aikido lo referencia como
   AIKIDO-2026-894615): **no hay versión parcheada publicada** — 4.0.9 es la última de la
   línea 4.0.x y el fix está en `master` de eclipse-ee4j/jaxb-ri sin release
   (eclipse-ee4j/jaxb-ri#2031). OSV aún no indexa el mapeo Maven del advisory (registro con
   `package: null` y `POST /v1/query` respondiendo 400 durante la oleada de noviembre), por lo
   que la expiración se comprueba vía Maven Central con `fixedVersion: 4.0.10` (si jaxb-ri
   publicara con otra numeración, revisar manualmente). Alcance: `jaxb-core` llega de forma
   transitiva y *runtime* vía Hibernate; la aplicación **no parsea XML no confiable** — todas
   las entradas pasan por DTOs JSON explícitos y ningún endpoint acepta XML. No hay superficie
   explotable en este despliegue.

Excepto estas dos excepciones auditadas, el classpath no tiene vulnerabilidades reales
pendientes (últimas revisiones:
`docs/security/informe-vulnerabilidades-2026-11-30.md` y `informe-vulnerabilidades-2026-10-30.md`).
