# SAST: CodeQL (`java-kotlin` + `actions`)

## Cobertura

`.github/workflows/codeql.yml` ("CodeQL Advanced") analiza el backend con CodeQL:

- `java-kotlin` (`build-mode: manual`): `actions/setup-java` con JDK 21 antes de `init` y
  `./mvnw -B -DskipTests package` para compilar sin ejecutar tests.
- `actions` (`build-mode: none`): analiza los workflow YAML de `.github/workflows` buscando
  inyección de scripts en `run:` y acciones sin fijar.

Disparadores: `push` y `pull_request` sobre `main` y `schedule` semanal (`cron: '24 23 * * 3'`, el
mismo que los tres frontends). Permisos del job: `security-events: write`, `packages: read`,
`actions: read`, `contents: read`.

Versiones fijadas a SHA completo (convención del monorepo):

| Acción | Versión | SHA |
|---|---|---|
| `actions/checkout` | `v7.0.1` | `3d3c42e5aac5ba805825da76410c181273ba90b1` |
| `actions/setup-java` | `v6.3.0` | `d1374f8ac74474200d16ef8ecee22c7ae7a51880` |
| `github/codeql-action/init` y `analyze` | `v4.39.7` | `536ab0cf61cdc964bbc218ac93b5274e7c297b2c` |

Suite de consultas: `default` (paridad con los frontends). El endurecimiento a
`security-extended`/`security-and-quality` es un change posterior.

## Evidencia y comprobación

- Resultados en *Security → Code scanning* con categorías `/language:java-kotlin` y
  `/language:actions`.
- Checks por PR: `Analyze (java-kotlin)` y `Analyze (actions)` (obligatorios por la política de
  checks verdes de `AGENTS.md`).
- Inventario:

```bash
gh api repos/isidromerayo/TFG_UNIR-backend/code-scanning/alerts?per_page=100
gh api repos/isidromerayo/TFG_UNIR-backend/code-scanning/analyses?per_page=20
```

## Inventario inicial (2026-12-23, PR #241)

| Herramienta / categoría | Resultados | Reglas | Alertas abiertas |
|---|---|---|---|
| CodeQL `/language:java-kotlin` | 0 | 76 | 0 |
| CodeQL `/language:actions` | 0 | 17 | 0 |

El análisis diff-shaped del PR #241 no reportó resultados. El primer análisis de `main` tras el
merge (2026-12-23) detectó 4 alertas nuevas:

| Alerta | Regla | Severidad | Ruta | Resolución |
|---|---|---|---|---|
| #6 | `actions/missing-workflow-permissions` | medium | `.github/workflows/maven.yml:20` | Corregida con `permissions: contents: read` |
| #7 | `actions/missing-workflow-permissions` | medium | `.github/workflows/notify-monorepo.yml:19` | Corregida con `permissions: {}` (el dispatch usa `MONOREPO_DISPATCH_TOKEN`) |
| #8 | `actions/missing-workflow-permissions` | medium | `.github/workflows/sonarqube.yml:12` | Corregida con `permissions: contents: read` |
| #9 | `java/spring-disabled-csrf-protection` | high | `src/main/java/eu/estilolibre/tfgunir/backend/security/WebSecurityConfig.java:96-98` | Dismissed `won't fix`: API stateless con JWT en cabecera Authorization, sin cookies de sesión |

Las 3 alertas históricas de *Code scanning* en este repositorio pertenecen a **SonarCloud** (no a
CodeQL) y están cerradas: #3 `fixed`, severidad `high` (`githubactions:S7630`,
`.github/workflows/notify-monorepo-workflow-content.yml:21`); #1 y #2 `dismissed`, severidad `high`
(`java:S6437` y `secrets:S6703`, `src/main/resources/application.properties:12`).

## Triaje de hallazgos

- **Hallazgo real**: se corrige en la misma rama o se abre una incidencia de seguridad antes de
  fusionar el PR.
- **Falso positivo**: se descarta (dismissal) en *Code scanning* con motivo y alcance, y se
  registra una entrada en la tabla siguiente con la fecha y el PR donde se decidió.
- No se desactivan reglas ni lenguajes completos para ocultar hallazgos.

### Dismissals registrados

| Alerta | Regla | Severidad | Ruta | Motivo | Alcance | Fecha / PR |
|---|---|---|---|---|---|---|
| #9 | `java/spring-disabled-csrf-protection` | high | `src/main/java/eu/estilolibre/tfgunir/backend/security/WebSecurityConfig.java:96-98` | API stateless con JWT en cabecera `Authorization`, sin cookies de sesión: CSRF no aplica | Decisión ya documentada en `AGENTS.md` y `docs/security/informe-security-review-2026-11-06.md`; dismissal `won't fix` en GitHub | 2026-12-23 / este PR |

## Frontera con el resto de la seguridad

CodeQL cubre código propio (Java y workflows). Las dependencias empaquetadas en el JAR las cubren
Grype, OSV Scanner y Trivy sobre el SBOM (`sca-tooling.md`); el análisis estático adicional de
calidad/seguridad lo aportan SonarCloud, SpotBugs y Codacy.
