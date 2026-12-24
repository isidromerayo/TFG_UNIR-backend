# Documentación de Seguridad

Documentación relacionada con seguridad, autenticación y migración a BCrypt.

## 📚 Índice de Documentos

### Quick Start

- **[QUICK_START_BCRYPT.md](QUICK_START_BCRYPT.md)** - Inicio rápido para migración BCrypt
  - Comando único para ejecutar todo
  - Pruebas básicas
  - Solución rápida de problemas

### Guías Completas

- **[BCRYPT_MIGRATION_SUMMARY.md](BCRYPT_MIGRATION_SUMMARY.md)** - Resumen ejecutivo de la migración
  - Cambios realizados
  - Archivos modificados y creados
  - Usuarios de prueba
  - Checklist de verificación
  - Próximos pasos

- **[BUILD_AND_TEST_BCRYPT.md](BUILD_AND_TEST_BCRYPT.md)** - Guía detallada paso a paso
  - Construcción de imagen Docker
  - Verificación de base de datos
  - Pruebas desde frontend
  - Troubleshooting completo

- **[LESSONS_LEARNED.md](LESSONS_LEARNED.md)** - Lecciones aprendidas durante la migración
  - Problemas encontrados y soluciones
  - Checklist de migración
  - Comandos útiles
  - Recomendaciones para futuros proyectos

### Issues y PRs

- **[PR_SNYK_TIMING_ATTACK.md](PR_SNYK_TIMING_ATTACK.md)** - Pull Request para fix de timing attack
  - Descripción del problema
  - Solución implementada
  - Cambios en el código
  - Testing

- **[SNYK_SECURITY_ISSUE.md](SNYK_SECURITY_ISSUE.md)** - Análisis del issue de Snyk (✅ resuelto: BCrypt + JWT externo)
  - Detalles de la vulnerabilidad
  - Impacto
  - Recomendaciones

### Planes de impacto

- **[plan-impacto-frontends-2026-11-10.md](plan-impacto-frontends-2026-11-10.md)** - Impacto de #183/#184/#185 en
  Angular, React y Vue3: token `Bearer` sin enviar (P0), contraseña 8-72, `429` y manejo de `401/403`

### Informes de vulnerabilidades

- **[informe-vulnerabilidades-2026-12-24.md](informe-vulnerabilidades-2026-12-24.md)** - Fallo del SCA programado del 24/12/2026
  - OSV Scanner marca `GHSA-j78m-9g88-c867` / CVE-2026-142242 en `jjwt-impl` 0.13.0 (HIGH, sin parche upstream)
  - El backend sólo valida JWS HS256 con `parseSignedClaims` (no procesa JWE comprimidos): se acepta con excepción auditada en `osv-scanner.toml` + registro
- **[informe-vulnerabilidades-2026-12-18.md](informe-vulnerabilidades-2026-12-18.md)** - Revisión de los avisos de Spring del 17/12/2026
  - Bump de Boot 4.1.3 → 4.1.4: Framework 7.0.12, Security 7.1.4, Jackson 3.1.9, Hibernate 7.4.18 y Data 2026.0.4
  - Tomcat 11.0.30 y pgjdbc 42.7.15 pasan al BOM (se retiran overrides); jaxb 4.0.10 se mantiene
  - 76 UT + 49 IT + SpotBugs en verde; SCA de imagen publicada falla por paquetes Ubuntu (se reconstruye en 0.7.11)
- **[informe-vulnerabilidades-2026-11-30.md](informe-vulnerabilidades-2026-11-30.md)** - Última revisión de dependencias
  - Oleada Spring del 19/11/2026: ~90 advisories, 5 CRITICAL — **no ingeridos aún por OSV (Maven)/NVD**, los gates de CI quedaron en verde; detección por triaje manual contra spring.io
  - CVE-2026-59414/59273/59389/59410/59373/59313 triados y cubiertos con el bump a Boot **4.1.3** (Framework 7.0.11, Security 7.1.3, Jackson 3.1.8)
  - Retirados los overrides provisionales de `jackson-databind` 3.1.8 y `spring-boot-security` 4.1.3 (absorbidos por el BOM)
  - Fix extra: SpotBugs EI_EXPOSE_REP2 en `CorsConfig` (fallo latente en `main` desde #190; CI no ejecuta SpotBugs)
- **[informe-security-review-2026-11-06.md](informe-security-review-2026-11-06.md)** - Revisión de código con la skill `security-review`
  - 3 CRITICAL, 3 HIGH, 4 MEDIUM, 4 LOW, 4 INFO
  - Remediados C-1/C-2/C-3 en `main` (PR #183: filtro JWT + deny-by-default + anti-IDOR)
  - H-1/M-3/M-4 en `main` (PR #184: secretos obligatorios, sin valores por defecto)
  - H-2 (rate limiting + contraseñas 8-72) y L-1 (timing) remediados el 2026-11-10
- **[informe-vulnerabilidades-2026-10-30.md](informe-vulnerabilidades-2026-10-30.md)** - Revisión anterior de dependencias
  - CVE-2026-116802/116803/116804 (DOMPurify 3.4.16) → `swagger-ui` 5.34.1 con DOMPurify 3.4.17
  - springdoc 3.2.0: retirados los pins de `springdoc-openapi-starter-common` y alineado el webjar
  - Retirados los overrides de Tomcat 11.0.26 y Jackson 3.1.6 (Boot 4.1.2 gestiona 11.0.27 y 3.1.7)
  - Falsos positivos restantes del escáner NVD sobre Boot 4.1.2
- **[informe-vulnerabilidades-2026-10-15.md](informe-vulnerabilidades-2026-10-15.md)** - Revisión anterior de dependencias
  - CVE-2026-109344 y CVE-2026-109345 (DOMPurify < 3.4.16) en el webjar `swagger-ui` → bump a 5.33.2
  - springdoc mantiene la versión del webjar *baked-in*: requiere también `springdoc.swagger-ui.version`
  - Falsos positivos restantes del escáner NVD
- **[informe-vulnerabilidades-2026-10-02.md](informe-vulnerabilidades-2026-10-02.md)** - Revisión anterior de dependencias
  - 10 CVEs nuevos de Tomcat 11.0.25 remediados (bump a 11.0.26)
  - Falsos positivos del escáner NVD
  - Limitación: NVD "Awaiting Enrichment" y triaje manual
- **[informe-vulnerabilidades-2026-09-08.md](informe-vulnerabilidades-2026-09-08.md)** - Revisión previa (migración a Spring Boot 4)

## 🚀 Flujo de Trabajo Recomendado

### Para Desarrolladores Nuevos

1. Lee **[QUICK_START_BCRYPT.md](QUICK_START_BCRYPT.md)**
2. Ejecuta `../../scripts/build-and-test-bcrypt.sh`
3. Prueba login con `../../scripts/test-login.sh`

### Para Revisión Completa

1. Lee **[BCRYPT_MIGRATION_SUMMARY.md](BCRYPT_MIGRATION_SUMMARY.md)**
2. Revisa **[BUILD_AND_TEST_BCRYPT.md](BUILD_AND_TEST_BCRYPT.md)**
3. Consulta **[PR_SNYK_TIMING_ATTACK.md](PR_SNYK_TIMING_ATTACK.md)**

### Para Troubleshooting

1. Consulta sección Troubleshooting en **[BCRYPT_MIGRATION_SUMMARY.md](BCRYPT_MIGRATION_SUMMARY.md)**
2. Revisa **[BUILD_AND_TEST_BCRYPT.md](BUILD_AND_TEST_BCRYPT.md)** sección de problemas comunes

## 🔐 Conceptos de Seguridad

### BCrypt

BCrypt es un algoritmo de hashing de contraseñas diseñado para ser lento y resistente a ataques de fuerza bruta.

**Características:**
- Salt automático único por contraseña
- Work factor ajustable (10 rounds = 2^10 iteraciones)
- Comparación constant-time (previene timing attacks)

**Implementación:**
```java
BCryptPasswordEncoder encoder = new BCryptPasswordEncoder();
String hash = encoder.encode("password");
boolean matches = encoder.matches("password", hash);
```

### Timing Attacks

Un timing attack explota diferencias en el tiempo de ejecución para obtener información sobre datos secretos.

**Problema:**
```java
// ❌ VULNERABLE: Comparación directa
if (password.equals(storedPassword)) {
    // La comparación se detiene en el primer carácter diferente
}
```

**Solución:**
```java
// ✅ SEGURO: Comparación constant-time
boolean matches = passwordEncoder.matches(password, storedHash);
// Siempre toma el mismo tiempo, independientemente de dónde difiera
```

### Hashing vs Encriptación

| Aspecto | Hashing | Encriptación |
|---------|---------|--------------|
| Reversible | ❌ No | ✅ Sí |
| Uso | Contraseñas | Datos sensibles |
| Algoritmos | BCrypt, Argon2 | AES, RSA |
| Verificación | Comparar hashes | Desencriptar |

## 📌 Advisories aceptados (sin parche upstream)

- **[accepted-advisories.md](accepted-advisories.md)** — registro de CVEs aceptados porque no existe
  versión parcheada, y su revisión automática
  (`../../scripts/check-accepted-advisories.sh`, paso del workflow OWASP). Estado actual: 1
  advisory aceptado (`GHSA-j78m-9g88-c867`).

## 📊 Estado Actual

### ✅ Implementado

- [x] BCrypt en backend (SecurityConfig.java)
- [x] Comparación constant-time (LoginController.java)
- [x] Contraseñas hasheadas en BD (dump.mariadb.sql)
- [x] Scripts de testing automatizados
- [x] Documentación completa
- [x] `/api/usuarios` oculto (Spring Data REST `exported = false`)
- [x] Autorización por JWT validado (`JwtAuthenticationFilter`, 2026-11-06)
- [x] Deny-by-default en `WebSecurityConfig` (2026-11-06)
- [x] Anti-IDOR en `/api/usuarios/{id}/cursos` y `.../misCursosComprados` (2026-11-06)
- [x] Rate limiting en `POST /api/auth` (429 + `Retry-After`) y política de contraseñas 8-72 (2026-11-10)
- [x] Sin enumeración de cuentas por latencia (hash BCrypt señuelo, 2026-11-10)
- [x] Sin secretos por defecto: `JWT_SECRET` y `SPRING_DATASOURCE_PASSWORD` obligatorios, `JWT_SECRET` en compose (2026-11-10)

### ⏳ Pendiente

- [ ] Perfiles de producción (`show-sql=false`, `ddl-auto=validate`)
- [ ] CORS unificado (hoy duplicado en `WebConfig` y `WebSecurityConfig`)
- [ ] Probar desde los 3 frontends
- [ ] Publicar imagen Docker nueva

### ⚠️ Gaps conocidos

- ~~**Sin rate limiting**~~: `LoginRateLimiter` bloquea por IP con `429` y `Retry-After`.
- ~~**Secreto JWT por defecto**~~: `JWT_SECRET` y `SPRING_DATASOURCE_PASSWORD` son obligatorios (PR #184).
- Informe completo: [informe-security-review-2026-11-06.md](informe-security-review-2026-11-06.md).

## 🔗 Referencias Externas

- [BCrypt Wikipedia](https://en.wikipedia.org/wiki/Bcrypt)
- [Spring Security Password Storage](https://docs.spring.io/spring-security/reference/features/authentication/password-storage.html)
- [OWASP Password Storage Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Password_Storage_Cheat_Sheet.html)
- [A Lesson in Timing Attacks](https://codahale.com/a-lesson-in-timing-attacks/)

## 📁 Archivos Relacionados

### Código Fuente
- `src/main/java/eu/estilolibre/tfgunir/backend/config/SecurityConfig.java`
- `src/main/java/eu/estilolibre/tfgunir/backend/controller/LoginController.java`

### Base de Datos
- `../../recursos/db/dump.mariadb.sql` - Datos con contraseñas hasheadas
- `../../recursos/db/create.mariadb.sql` - Esquema de BD
- `../../recursos/db/PASSWORDS_INFO.md` - Info de contraseñas
- `../../recursos/db/CHANGELOG_PASSWORDS.md` - Changelog
- `../../recursos/db/verify-passwords.py` - Script de verificación

### Scripts
- `../../scripts/build-and-test-bcrypt.sh` - Build y test automatizado
- `../../scripts/test-login.sh` - Pruebas de login
- `../../scripts/podman-pod.sh` - Gestión de contenedores

### Configuración
- `../../docker-compose.yml` - Configuración Docker
- `../../Dockerfile-db-postgresql` - Imagen PostgreSQL
- **Secretos obligatorios**: `POSTGRES_PASSWORD` y `JWT_SECRET` vienen del entorno (`.env`, ver
  `../../.env.example`); no hay valores por defecto en `application.properties`,
  `docker-compose.yml` ni `scripts/`. `JWT_SECRET` se genera con `openssl rand -base64 64`.

## 🆘 Soporte

Si encuentras problemas:

1. Revisa la sección Troubleshooting en los documentos
2. Verifica logs: `docker compose logs -f`
3. Ejecuta script de verificación: `../../recursos/db/verify-passwords.py`
4. Consulta el README de scripts: `../../scripts/README.md`

## 📝 Notas

- Las contraseñas de prueba son débiles intencionalmente (solo desarrollo)
- BCrypt con 10 rounds es el estándar actual (2024)
- En producción, usuarios deben establecer contraseñas fuertes
- La migración es compatible con código existente del backend
