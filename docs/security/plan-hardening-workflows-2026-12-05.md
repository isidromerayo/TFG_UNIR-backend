# Plan — Hardening de workflows: seguimiento del PR #217

| Campo | Valor |
|---|---|
| **Origen** | PR #217 (`fix(security): harden release/notify workflows against template injection`), squash **`1d454e6`** en `main` el 2026-12-05 |
| **Informe base** | [`informe-vulnerabilidades-2026-11-30.md`](informe-vulnerabilidades-2026-11-30.md) (addendum 04-12-2026) |
| **Ámbito** | `TFG_UNIR-backend` (`.github/workflows/` y `docs/`). El contrato del `client-payload` toca `TFG_UNIR-monorepo` solo si se decide adoptarlo |
| **Rama de este plan** | `security/workflow-hardening-followups` |
| **Fecha** | 2026-12-05 |

---

## 1. Contexto

El PR #217 eliminó la interpolación directa de contextos controlados por el usuario dentro de bloques
`run:` en `release.yml` (`inputs.release_version` / `inputs.next_version`) y `notify-monorepo.yml`
(`github.event.head_commit.message`, `pusher.name`): los valores pasan ahora por `env:` y el payload se
serializa con `jq -n --arg`.

Verificado en `main` tras el merge: `actionlint` limpio, **0 interpolaciones `${{ }}` en `run:`** en
ambos ficheros y dispatch al monorepo en verde (run
[47524120513](https://github.com/isidromerayo/TFG_UNIR-backend/actions/runs/47524120513)). Lo que
queda es **defensa en profundidad incompleta y documentación que sigue enseñando el patrón vulnerable**,
no un fallo explotable.

### Estado verificado (main @ `1d454e6`)

| Punto | Situación | Riesgo |
|---|---|---|
| `release.yml:156` y `:166` | `image: isidromerayo/spring-backend-tfg:${{ inputs.release_version }}` en `with:` | Bajo: los `anchore/*` ejecutan con argv (`exec.exec(cmd, args)`, sin shell) y el paso *Validate inputs* valida `X.Y.Z` antes |
| `notify-monorepo.yml` | Sin bloque `permissions:` (hereda `read` del repo) | Bajo: el dispatch usa un PAT, no el `GITHUB_TOKEN` |
| `maven.yml`, `sonarqube.yml` | Sin bloque `permissions:` | Bajo (default `read`) |
| `docs/workflows/github/notify-monorepo-workflow-content.yml` | Copia antigua: `toJSON(...)` en heredoc + payload interpolado + pin `repository-dispatch@v3.0.0` | Copy-paste peligroso |
| `docs/workflows/github/update-submodules-workflow-content.yml:30-53` | Interpola `github.event.client_payload.*` en `run:` | Copy-paste peligroso |
| Contrato del payload | El workflow real del monorepo **no lee** `client_payload`; solo lo hacen las copias de docs | Documentación inexacta |
| Gate automático | Nada impide que un PR reintroduzca el patrón | Sin detección temprana |

---

## 2. Trabajo propuesto

### T1 · P1 — Eliminar las interpolaciones restantes de `inputs` en `with:`

**Fichero:** `.github/workflows/release.yml`

**Cambio:** declarar las versiones una sola vez a nivel de job y consumirlas por `env` también en los
`with:`:

```yaml
jobs:
  release:
    name: Release
    env:
      RELEASE_VERSION: ${{ inputs.release_version }}
      NEXT_VERSION: ${{ inputs.next_version }}
```

- Eliminar los 6 bloques `env:` por paso que solo repetían `RELEASE_VERSION`/`NEXT_VERSION`
  (*validate*, *prepare*, *push*, *checkout tag*, *build image* y *create release*); los pasos que
  además usan `DRY_RUN` conservan solo esa variable.
- `release.yml:156` y `:166` → `image: isidromerayo/spring-backend-tfg:${{ env.RELEASE_VERSION }}`.
- Mantener el paso *Validate inputs* como primera línea de defensa (regex `X.Y.Z`).

**Aceptación:**
- `grep -n '\${{ inputs\.' .github/workflows/release.yml` solo devuelve las líneas del bloque `env:`
  del job y los `env:`/`if:` de `dry_run` (ninguna dentro de `run:` ni de `with:`).
- `actionlint` 0 issues y `printf '%s' "$v"` en la validación (nit de shell, ver T6).
- Prueba manual post-merge: *Release* con `dry_run=true`.

### T2 · P1 — `permissions:` explícitos (mínimo privilegio)

**Ficheros:** `.github/workflows/notify-monorepo.yml`, `maven.yml`, `sonarqube.yml`

```yaml
permissions:
  contents: read
```

`security-osv.yml` y `security-trivy.yml` ya declaran permisos a nivel de job (`security-events: write`);
añadir el `contents: read` de nivel superior es opcional y no cambia el comportamiento (el job los
sobrescribe).

**Aceptación:** `grep -L '^permissions:' .github/workflows/*.yml` → vacío; workflows de PR en verde.

### T3 · P1 — Docs que enseñan el patrón vulnerable

**Ficheros:** `docs/workflows/github/notify-monorepo-workflow-content.yml`,
`docs/workflows/github/update-submodules-workflow-content.yml`

- `notify-monorepo-workflow-content.yml`: sustituir su contenido por el del workflow real endurecido
  (`env` + `jq -n --arg`, pin `repository-dispatch@28959ce8…# v4.0.1`), o borrarlo y enlazar al
  workflow real para que no haya dos fuentes de verdad.
- `update-submodules-workflow-content.yml`: pasar los `client_payload.*` por `env:` y dejar de
  interpolarlos en `run:` (incluye el `git commit -m` multilínea, que hoy rompe con comillas en el
  mensaje); actualizar `actions/checkout@v4` → SHA fijado.
- Añadir en `informe-vulnerabilidades-2026-11-30.md` una línea al addendum: hallazgo tratado en
  #217 y residuales enlazados a este plan.

**Aceptación:** `grep -Rn 'client_payload\.[a-z]* }}' docs/` no devuelve interpolaciones dentro de
`run:`; los YAML de docs parsean (`python3 -c 'yaml.safe_load(...)'`).

### T4 · P2 — Contrato del payload documentado

**Fichero nuevo:** `docs/workflows/github/PAYLOAD_CONTRACT.md`

- Campos emitidos (`repository`, `ref`, `sha`, `commit_message`, `pusher`, `timestamp`), tipo string,
  y que en `workflow_dispatch` llegan vacíos (`""`).
- Estado real del consumo: el `update-submodules.yml` del monorepo **no usa el payload**; actualiza
  por puntero de submódulo. Dejarlo escrito para no prometer un contrato que nadie cumple.
- Adopción opcional (PR aparte en `TFG_UNIR-monorepo`): consumir `client_payload.sha`/`repository` por
  `env` para fijar el submódulo al commit exacto en vez de `git pull` a la rama.
- Nota de límites: `client-payload` viaja dentro del evento (máx. ~64 KB); un mensaje de commit
  gigante podría hacer fallar el dispatch (hoy no hay guarda).

**Aceptación:** documento enlazado desde `docs/workflows/github/` y desde el addendum del informe;
revisado contra el workflow real del monorepo.

### T5 · P2 — Gate automático (actionlint + reglas propias)

**Fichero nuevo:** `scripts/check-workflows.sh` (+ sección en `scripts/README.md`, regla del repo)

El script:

1. **actionlint** fijado (v1.7.7, `sha256 023070a287cd8cccd71515fedc843f1985bf96c436b7effaecce67290e7e0757`),
   descargado a caché y verificado; falla si no coincide.
2. **Regla propia:** falla si algún `run:` contiene `${{ }}` (parser YAML, no `grep` a ciegas).
3. **Regla propia:** falla si un workflow no declara `permissions:`.
4. Salida con el mismo formato que `security-check.sh`.

Encaje en CI: job independiente `lint-workflows` al principio de `maven.yml` (segundos, sin JDK),
ejecutado en `pull_request` y `push` a `main`.

**Aceptación:** el script pasa en `main`; un PR de prueba con `${{ github.event.* }}` en un `run:` lo
pone en rojo; documentado en `scripts/README.md`.

### T6 · P3 — Nits de shell y visibilidad

- `release.yml:54`: `echo "$v" | grep -Eq` → `printf '%s' "$v" | grep -Eq` (evita líos con `-n`/`-e`).
- `name: Release` (sin versión) se mantiene por el flag de Aikido, pero añadir
  `echo "Release v$RELEASE_VERSION" >> "$GITHUB_STEP_SUMMARY"` en *Validate inputs* para no perder la
  versión en la UI.
- Opcional: guarda de longitud del payload en `notify-monorepo.yml` (fallar con mensaje claro si el
  JSON supera ~60 KB).

---

## 3. Secuencia de PRs

| PR | Contenido | Rama | Riesgo |
|---|---|---|---|
| **A** | Este plan + T1 + T2 | `security/workflow-hardening-followups` | Bajo; cambios de CI, se prueba con `dry_run` tras merge |
| **B** | T3 + T4 (docs) | `docs/hardening-workflows-followups` | Nulo (solo documentación) |
| **C** | T5 (script + job `lint-workflows`) | `ci/actionlint-workflows` | Bajo; el propio PR demuestra el gate |
| **D** (opcional, otro repo) | T4 adopción del payload en `TFG_UNIR-monorepo` | `ci/consume-submodule-payload` | Medio: toca el flujo de sincronización |

Regla del repo para las cuatro: rama + PR (squash, Conventional Commits) y **ningún check en rojo o
pendiente** antes de fusionar (incluidos los no requeridos; los jobs de `sca.yml` con `if: release`
salen `skipping`, que es lo esperado).

## 4. Verificación

```bash
# Estático (tras T5)
./scripts/check-workflows.sh

# Estado de las interpolaciones (tras T1)
grep -n '\${{ inputs\.' .github/workflows/release.yml
python3 - <<'PY'
import glob,re,yaml
pat=re.compile(r'\$\{\{[^}]*\}\}')
for f in glob.glob('.github/workflows/*.yml'):
    d=yaml.safe_load(open(f))
    hits=[m for j in (d.get('jobs') or {}).values() for s in (j.get('steps') or [])
          if 'run' in s for m in pat.findall(str(s['run']))]
    if hits: print(f, hits)
PY

# Release end-to-end (workflow_dispatch: sólo se prueba tras mergear)
gh workflow run "Release" --repo isidromerayo/TFG_UNIR-backend \
  -f release_version=0.8.0 -f next_version=0.8.1 -f dry_run=true

# Notify (se dispara solo con el push a main; comprobar el run y el dispatch del monorepo)
gh run list --repo isidromerayo/TFG_UNIR-backend --workflow notify-monorepo.yml --limit 3
```

## 5. Riesgos y notas

- **`env` en `with:`**: soportado por GitHub Actions y por actionlint (probado); no requiere cambiar
  la estructura de jobs.
- **Job-level `env`**: simplifica T1, pero cualquier paso nuevo hereda las versiones; documentarlo en
  el comentario del job.
- **Aikido**: la regla de template injection mira `run:`; T1 es coherencia, no un fix urgente. Si en
  el futuro marca `with:`, la solución ya estará puesta.
- **Docs**: al ser copias manuales, pueden volver a divergir; la opción "una sola fuente de verdad"
  (borrar la copia y enlazar al workflow real) es la más barata a medio plazo.
- **No aplica TDD** (no hay código Java): la verificación es estática + corridas reales de workflow.

## 6. Definición de hecho

- [ ] T1, T2 mergeados y `release` probado con `dry_run=true` post-merge.
- [ ] T3, T4 mergeados: ninguna doc interpola contextos en `run:` y el contrato refleja la realidad.
- [ ] T5 activo: el job `lint-workflows` corre en PRs y falla ante una regresión.
- [ ] Addendum del informe 30-11 actualizado con el estado final.
