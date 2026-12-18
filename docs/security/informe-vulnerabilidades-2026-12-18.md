# Informe de vulnerabilidades — 18/12/2026

## Contexto: ciclo mensual de Spring del 17/12/2026

Spring publicó el **17/12/2026** su lote mensual de avisos de seguridad y liberó Spring Boot
**4.1.4** y **4.2.1** el 18/12. El backend estaba en Boot **4.1.3** (Framework 7.0.11, Security
7.1.3, Jackson 3.1.8, Hibernate 7.4.15), por lo que las librerías presentes en el classpath
quedaban dentro de los rangos afectados de Framework/Security hasta el bump.

## Remediación

Bump del parent `spring-boot-starter-parent` **4.1.3 → 4.1.4**. Versiones resueltas
(`./mvnw help:evaluate`):

| Componente | 4.1.3 | 4.1.4 |
|---|---|---|
| Spring Framework | 7.0.11 | **7.0.12** |
| Spring Security | 7.1.3 | **7.1.4** |
| Jackson BOM | 3.1.8 | **3.1.9** |
| Hibernate | 7.4.15.Final | **7.4.18.Final** |
| Spring Data BOM | 2026.0.3 | **2026.0.4** |
| Tomcat (override) | 11.0.30 | **11.0.30 (BOM)** |
| pgjdbc (override) | 42.7.15 | **42.7.15 (BOM)** |
| glassfish-jaxb (override) | 4.0.10 | **4.0.10 (se mantiene)** |

- Se **retiran los overrides** `<tomcat.version>` y `<postgresql.version>`: el BOM de 4.1.4 ya
  gestiona 11.0.30 y 42.7.15.
- Se mantiene `<glassfish-jaxb.version>4.0.10</glassfish-jaxb.version>`: el BOM sigue en 4.0.9.
- Se mantiene el override de `swagger-ui` 5.34.1 (DOMPurify 3.4.17, no gestionado por Boot).

Los avisos del lote del 17/12 que afectan a módulos **ausentes** del classpath no aplican:
Spring LDAP (`CVE-2026-59455` CRITICAL, `CVE-2026-59456`), Spring Integration
(`CVE-2026-123882`), Spring Cloud Commons/Gateway/Config, Spring AI, Spring Authorization Server y
Spring Cloud Config. Los avisos de Framework y Security que sí afectan al backend quedan cubiertos
por las versiones del BOM de 4.1.4.

## Verificación

```bash
./mvnw -B -q clean test                 # 76 tests, 0 fallos (16 clases)
./mvnw -B -q compile spotbugs:check     # 0 bugs
./mvnw -B -Pintegration-tests verify    # 49 IT, 0 fallos (8 clases), BUILD SUCCESS
./mvnw -B -q help:evaluate -Dexpression=spring-framework.version -DforceStdout   # 7.0.12
./mvnw -B -q help:evaluate -Dexpression=spring-security.version -DforceStdout    # 7.1.4
./mvnw -B -q help:evaluate -Dexpression=jackson-bom.version -DforceStdout        # 3.1.9
./mvnw -B -q help:evaluate -Dexpression=hibernate.version -DforceStdout          # 7.4.18.Final
./mvnw -B -q help:evaluate -Dexpression=tomcat.version -DforceStdout             # 11.0.30
./mvnw -B -q help:evaluate -Dexpression=postgresql.version -DforceStdout         # 42.7.15
./mvnw -B -q help:evaluate -Dexpression=glassfish-jaxb.version -DforceStdout     # 4.0.10
```

## Hallazgo SCA del 18/12 sobre la imagen publicada (no es Spring)

El run programado `50250673149` (`SCA` del 18/12 07:44Z) falló en el job
**Imagen publicada (spring-backend-tfg)** porque Grype detectó 4 hallazgos en la imagen
`spring-backend-tfg:latest` (build 0.7.10):

| Severidad | CVE | Paquete | Versión imagen | Fix disponible |
|---|---|---|---|---|
| High | CVE-2026-150246 | `login.defs` / `passwd` | 1:4.17.4-2ubuntu3.1 | 1:4.17.4-2ubuntu3.2 |
| Medium | CVE-2026-56391 | `coreutils` | 9.5-1ubuntu2+0.0.0~ubuntu25 | 9.7-3ubuntu2.1 |
| Low | CVE-2025-5278 | `coreutils` | 9.5-1ubuntu2+0.0.0~ubuntu25 | 9.7-3ubuntu2.1 |

Son **paquetes del sistema Ubuntu** de la imagen base, no dependencias Maven. El escaneo del
JAR (`grype-repository.json`) tiene **0 matches** y OSV/Trivy del SBOM están en verde. La release
**0.7.11** reconstruye la imagen con `apt-get update && apt-get upgrade -y`; verificar su escaneo
(`Imagen publicada`) tras publicarla. Si Ubuntu aún no publica el fix en la serie de la base
fijada, se valorará actualizar el digest base o excepción temporal documentada; no es un CVE de
Spring.

## Estado

- Classpath Maven: **0 vulnerabilidades reales pendientes** con Boot 4.1.4 (el fallo de la imagen
  publicada es de paquetes Ubuntu y se corrige en la reconstrucción de 0.7.11).
- `accepted-advisories.md`: **0 advisories aceptados**.
