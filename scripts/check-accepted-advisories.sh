#!/usr/bin/env bash
#
# check-accepted-advisories.sh
#
# Comprueba que los advisories "aceptados" (aquellos sin parche upstream cuando
# se aceptaron) sigan sin solución publicada. Regla y registro:
# docs/security/accepted-advisories.md
#
# Si OSV ya publica una versión parcheada para nuestro paquete/ecosistema, este
# script falla: hay que actualizar la dependencia (o el override) y retirar el
# silencio en la misma iteración (borrar la entrada del registro y retirar la
# regla equivalente de .grype.yaml / osv-scanner.toml).
#
# También falla si .grype.yaml o osv-scanner.toml contienen una regla de
# excepción sin su entrada correspondiente en el registro.
#
# Uso:      ./scripts/check-accepted-advisories.sh [ruta-al-registro]
# Requiere: bash, curl, jq  (OSV_API=https://api.osv.dev configurable)
#
set -uo pipefail

REGISTRY="${1:-docs/security/accepted-advisories.md}"
OSV_API="${OSV_API:-https://api.osv.dev}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

die() { echo "❌ $*" >&2; exit 1; }

[ -f "$REGISTRY" ] || die "no existe el registro de advisories aceptados: $REGISTRY"

REGISTRY_JSON="$(awk '/^```json accepted-advisories$/{f=1;next} f && /^```$/{f=0} f' "$REGISTRY")"
[ -n "$REGISTRY_JSON" ] || die "no se encontró el bloque de registro (json accepted-advisories) en $REGISTRY"
printf '%s' "$REGISTRY_JSON" | jq -e . >/dev/null 2>&1 || die "el bloque json del registro no es JSON válido"

ECOSYSTEM="$(printf '%s' "$REGISTRY_JSON" | jq -r '.ecosystem // ""')"
[ -n "$ECOSYSTEM" ] || die "el registro debe declarar \"ecosystem\""

TOTAL="$(printf '%s' "$REGISTRY_JSON" | jq -r '.advisories | length')"
echo "🔎 Advisories aceptados en el registro: $TOTAL (ecosystem: $ECOSYSTEM)"
echo

FAILS=0
OFFLINE=0

# --- Consistencia con las reglas de Grype --------------------------------
# Cada `ignore` declarado en .grype.yaml debe tener una entrada con el mismo
# id en el registro. Un silencio en Grype sin registro es una excepción no
# auditada y hace fallar la revisión.
GRYPE_CONFIG="${GRYPE_CONFIG:-.grype.yaml}"
if [ -f "$GRYPE_CONFIG" ]; then
  GRYPE_IDS="$(awk '
    /^ignore:[[:space:]]*\[\][[:space:]]*$/ { exit }
    /^[[:space:]]*-[[:space:]]*vulnerability:[[:space:]]*/ {
      sub(/^[[:space:]]*-[[:space:]]*vulnerability:[[:space:]]*/, "")
      gsub(/["\047]/, "")
      print
    }
  ' "$GRYPE_CONFIG")"
  while IFS= read -r GID; do
    [ -n "$GID" ] || continue
    if ! printf '%s' "$REGISTRY_JSON" | jq -e --arg id "$GID" \
      '[.advisories[]? | select(.id == $id)] | length > 0' >/dev/null 2>&1; then
      echo "❌ $GID: regla de Grype en $GRYPE_CONFIG sin entrada en $REGISTRY."
      FAILS=$((FAILS + 1))
    fi
  done <<< "$GRYPE_IDS"
fi

# --- Consistencia con las reglas de OSV Scanner --------------------------
# Mismo criterio que Grype: cada `[[IgnoredVulns]]` de osv-scanner.toml debe
# tener una entrada con el mismo id en el registro.
OSV_CONFIG="${OSV_CONFIG:-osv-scanner.toml}"
if [ -f "$OSV_CONFIG" ]; then
  OSV_IDS="$(awk '
    /^[[:space:]]*\[\[IgnoredVulns\]\][[:space:]]*$/ { in_block = 1; next }
    /^[[:space:]]*\[/ { in_block = 0 }
    in_block && /^[[:space:]]*id[[:space:]]*=/ {
      sub(/^[[:space:]]*id[[:space:]]*=[[:space:]]*/, "")
      sub(/[[:space:]]*#.*$/, "")
      gsub(/["\047]/, "")
      print
    }
  ' "$OSV_CONFIG")"
  while IFS= read -r OID; do
    [ -n "$OID" ] || continue
    if ! printf '%s' "$REGISTRY_JSON" | jq -e --arg id "$OID" \
      '[.advisories[]? | select(.id == $id)] | length > 0' >/dev/null 2>&1; then
      echo "❌ $OID: regla de OSV en $OSV_CONFIG sin entrada en $REGISTRY."
      FAILS=$((FAILS + 1))
    fi
  done <<< "$OSV_IDS"
fi

if [ "$TOTAL" -eq 0 ]; then
  if [ "$FAILS" -gt 0 ]; then
    echo "❌ $FAILS regla(s) de Grype/OSV sin entrada en el registro."
    exit 1
  fi
  echo "✅ No hay advisories aceptados: nada que revisar."
  exit 0
fi

while IFS=$'\t' read -r ID PKG VER ROUTE SOURCE GROUP FIXED; do
  SOURCE="${SOURCE:-osv}"

  # 0) Excepción conocida sólo por Grype/NVD (OSV aún no la tiene): se expira
  #    comprobando si la versión parcheada ya está publicada en Maven Central.
  if [ "$SOURCE" = "grype" ]; then
    if [ -z "$GROUP" ] || [ -z "$FIXED" ]; then
      echo "❌ $ID: entrada grype sin mavenGroup/fixedVersion."
      FAILS=$((FAILS + 1))
      continue
    fi
    GROUP_PATH="$(printf '%s' "$GROUP" | tr '.' '/')"
    CENTRAL_URL="https://repo1.maven.org/maven2/${GROUP_PATH}/${PKG}/${FIXED}/${PKG}-${FIXED}.pom"
    HTTPC="$(curl -sS -o /dev/null -w '%{http_code}' "$CENTRAL_URL" 2>/dev/null)"
    RCC=$?
    if [ "$RCC" -ne 0 ]; then
      OFFLINE=1
      break
    fi
    case "$HTTPC" in
      200)
        echo "❌ $ID ($PKG@$VER): YA HAY PARCHE publicado → $FIXED"
        echo "   Acción: sube $PKG, retira el ignore de .grype.yaml y borra la entrada de $REGISTRY."
        FAILS=$((FAILS + 1))
        ;;
      404)
        echo "✅ $ID ($PKG@$VER): fix $FIXED aún no publicado en Maven Central. Ruta: $ROUTE"
        ;;
      *)
        echo "⚠️  $ID: no se pudo comprobar Maven Central (HTTP $HTTPC)."
        OFFLINE=1
        break
        ;;
    esac
    continue
  fi

  ADV=""

  # 1) Advisory por id (GHSA / OSV / CVE)
  HTTP="$(curl -sS -o "$TMP/adv.json" -w '%{http_code}' "$OSV_API/v1/vulns/$ID" 2>/dev/null)"
  RC=$?
  if [ "$RC" -eq 0 ] && [ "$HTTP" = "200" ]; then
    ADV="$(cat "$TMP/adv.json")"
  elif [ "$RC" -ne 0 ]; then
    OFFLINE=1
    break
  fi

  # 2) Fallback / comprobación de alcance: consulta por paquete+versión y cruce de id o alias
  QUERY_PAYLOAD="$(jq -nc --arg n "$PKG" --arg e "$ECOSYSTEM" --arg v "$VER" \
    '{package:{name:$n,ecosystem:$e},version:$v}')"
  HTTPQ="$(curl -sS -o "$TMP/query.json" -w '%{http_code}' -X POST "$OSV_API/v1/query" \
    -H 'Content-Type: application/json' -d "$QUERY_PAYLOAD" 2>/dev/null)"
  RCQ=$?
  if [ "$RCQ" -ne 0 ] || [ "$HTTPQ" != "200" ]; then
    OFFLINE=1
    break
  fi

  if [ -z "$ADV" ]; then
    ADV="$(jq -c --arg id "$ID" \
      '[.vulns[]? | select(.id == $id or ((.aliases // []) | index($id)))] | first // empty' "$TMP/query.json")"
  fi

  if [ -z "$ADV" ] || [ "$ADV" = "null" ]; then
    echo "❌ $ID ($PKG@$VER): OSV no devuelve ese advisory. Revisa el id del registro."
    FAILS=$((FAILS + 1))
    continue
  fi

  # ¿Hay ya una versión parcheada publicada para NUESTRO paquete/ecosistema?
  FIXED="$(printf '%s' "$ADV" | jq -r --arg pkg "$PKG" --arg eco "$ECOSYSTEM" \
    '[.affected[]? | select(.package.name == $pkg and .package.ecosystem == $eco) | .ranges[]?.events[]?.fixed? // empty] | unique | join(", ")')"

  if [ -n "$FIXED" ]; then
    echo "❌ $ID ($PKG@$VER): YA HAY PARCHE publicado → $FIXED"
    echo "   Acción: sube $PKG (override), retira el silencio y borra la entrada de $REGISTRY."
    FAILS=$((FAILS + 1))
    continue
  fi

  # ¿El advisory sigue afectando a la versión registrada? (si no, el registro está obsoleto)
  STILL="$(jq -r --arg id "$ID" \
    '[.vulns[]? | select(.id == $id or ((.aliases // []) | index($id)))] | length' "$TMP/query.json")"

  if [ "$STILL" = "0" ]; then
    echo "⚠️  $ID ($PKG@$VER): OSV ya no lo asocia a esa versión. Revisa el registro (¿dependencia actualizada?)."
    FAILS=$((FAILS + 1))
  else
    echo "✅ $ID ($PKG@$VER): sigue sin parche publicado. Ruta: $ROUTE"
  fi
done < <(printf '%s' "$REGISTRY_JSON" | jq -r '.advisories[] | [.id, .package, .version, (.route // "-"), (.source // "osv"), (.mavenGroup // ""), (.fixedVersion // "")] | @tsv')

echo
if [ "$OFFLINE" -eq 1 ]; then
  echo "⚠️  No se pudo consultar OSV (¿sin red?). Revisión de advisories aceptados omitida."
  echo "::warning::check-accepted-advisories: OSV no accesible, revisión omitida"
  exit 0
fi

if [ "$FAILS" -gt 0 ]; then
  echo "❌ $FAILS advisory(ies) aceptado(s) requieren acción (ver arriba)."
  echo "   Regla: docs/security/accepted-advisories.md"
  exit 1
fi

echo "✅ Todos los advisories aceptados siguen sin parche publicado."
