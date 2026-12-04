#!/usr/bin/env bash
#
# security-check.sh — auditoría de seguridad rápida del backend (Maven).
#
# Equivalente a `pnpm security` de los frontends: ejecuta las herramientas rápidas
# disponibles localmente (OSV Scanner, Trivy) y el chequeo de advisories aceptados.
# OWASP Dependency-Check no se ejecuta aquí (es lento y depende de NVD); corre en
# el workflow `owasp-dependency-check-maven.yml` (schedule semanal + dispatch).
#
# Uso: ./scripts/security-check.sh
# Salida: 0 si no hay herramientas fallando por infraestructura; los hallazgos se
# reportan por pantalla (OSV/Trivy salen con código !=0 si encuentran vulnerabilidades).
# Excepción: 1 si Syft/Grype locales no coinciden con .sca-tools.env, porque el
# veredicto dejaría de ser comparable con el de CI.

set -uo pipefail

# Se pone a 1 si las versiones locales de Syft/Grype no coinciden con .sca-tools.env.
SCA_PARITY_FAILED=0

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}╔════════════════════════════════════════════════════════════╗${NC}"
echo -e "${BLUE}║  🔒 Auditoría de Seguridad — TFG_UNIR-backend (Maven)      ║${NC}"
echo -e "${BLUE}╚════════════════════════════════════════════════════════════╝${NC}"
echo ""

print_section() {
    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}  $1${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
}

# 1. OSV Scanner
print_section "1️⃣  OSV Scanner (pom.xml, transitivas)"

if command -v osv-scanner &> /dev/null; then
    if osv-scanner scan source --lockfile=pom.xml --format=table 2>&1; then
        echo -e "${GREEN}✅ OSV Scanner: sin vulnerabilidades${NC}"
    else
        echo -e "${RED}❌ OSV Scanner: vulnerabilidades detectadas (ver arriba)${NC}"
    fi
else
    echo -e "${YELLOW}⚠️  osv-scanner no instalado. Instalación: https://google.github.io/osv-scanner/ (o vía 'go install github.com/google/osv-scanner/v2/cmd/osv-scanner@latest')${NC}"
fi

# 2. Trivy
print_section "2️⃣  Trivy filesystem scan (pom.xml + JARs)"

if command -v trivy &> /dev/null; then
    # Trivy resuelve los POMs transitivos desde ~/.m2 y, si faltan, los descarga de
    # Maven Central (que puede responder 429 y bloquear la IP). Poblamos la caché y
    # forzamos el modo offline para no depender de la red.
    if [ -x ./mvnw ]; then
        echo -e "${BLUE}📦 Poblando caché Maven (~/.m2) antes del escaneo...${NC}"
        ./mvnw -q -B dependency:go-offline || echo -e "${YELLOW}⚠️  Caché Maven incompleta; el escaneo seguirá en modo offline${NC}"
    fi
    if trivy fs --offline-scan --scanners vuln --severity CRITICAL,HIGH --ignore-unfixed . 2>&1; then
        echo -e "${GREEN}✅ Trivy: sin vulnerabilidades CRITICAL/HIGH fijables${NC}"
    else
        echo -e "${RED}❌ Trivy: vulnerabilidades detectadas (ver arriba)${NC}"
    fi
else
    echo -e "${YELLOW}⚠️  trivy no instalado. Instalación: https://aquasecurity.github.io/trivy/ (o './scripts/install-trivy.sh' desde el monorepo)${NC}"
fi

# 3. Syft + Grype (SBOM del JAR + gate de vulnerabilidades)
print_section "3️⃣  Syft + Grype (SBOM del JAR)"

if [ -f .sca-tools.env ]; then
    # shellcheck disable=SC1091
    . ./.sca-tools.env
fi

if command -v syft &> /dev/null && command -v grype &> /dev/null; then
    SYFT_LOCAL="$(syft version 2>/dev/null | awk '/^Version:/{print $2}')"
    GRYPE_LOCAL="$(grype version 2>/dev/null | awk '/^Version:/{print $2}')"
    echo "  Syft:  ${SYFT_LOCAL} (esperado ${SYFT_VERSION:-?})"
    echo "  Grype: ${GRYPE_LOCAL} (esperado ${GRYPE_VERSION:-?})"
    if [ "${SYFT_LOCAL}" != "${SYFT_VERSION:-$SYFT_LOCAL}" ] || [ "${GRYPE_LOCAL}" != "${GRYPE_VERSION:-$GRYPE_LOCAL}" ]; then
        echo -e "${RED}❌ Versiones locales distintas de .sca-tools.env: el veredicto no es comparable con CI${NC}"
        SCA_PARITY_FAILED=1
    fi

    if [ -f target/backend.jar ]; then
        if syft "file:target/backend.jar" -o cyclonedx-json -q > sbom.cdx.json 2>/dev/null; then
            echo "  SBOM: sbom.cdx.json ($(jq -r '.components | length' sbom.cdx.json 2>/dev/null || echo '?') componentes)"
        else
            echo -e "${RED}❌ Syft no pudo generar el SBOM${NC}"
        fi

        if grype "sbom:sbom.cdx.json" --config .grype.yaml --only-fixed --fail-on high -q; then
            echo -e "${GREEN}✅ Grype: sin CRITICAL/HIGH fijables${NC}"
        else
            echo -e "${RED}❌ Grype: CRITICAL/HIGH fijables detectados${NC}"
        fi
    else
        echo -e "${YELLOW}⚠️  target/backend.jar no existe. Construye el JAR con: ./mvnw -B package -DskipTests${NC}"
    fi
else
    echo -e "${YELLOW}⚠️  syft/grype no instalados. Ver https://oss.anchore.com/docs/installation/${NC}"
fi

# 4. Advisories aceptados
print_section "4️⃣  Advisories aceptados (revisión de parche publicado)"

if [ -x ./scripts/check-accepted-advisories.sh ]; then
    ./scripts/check-accepted-advisories.sh
else
    echo -e "${YELLOW}⚠️  scripts/check-accepted-advisories.sh no disponible${NC}"
fi

echo ""
if [ "${SCA_PARITY_FAILED:-0}" -ne 0 ]; then
    echo -e "${RED}❌ Paridad local/CI rota: instala Syft ${SYFT_VERSION:-?} y Grype ${GRYPE_VERSION:-?} para que el veredicto sea comparable${NC}"
    exit 1
fi
echo -e "${BLUE}════════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}  Fin de la auditoría rápida. Para el escaneo profundo (OWASP):${NC}"
echo -e "${BLUE}  mvn org.owasp:dependency-check-maven:check -Dnvd.api.key=\$NVD_API_KEY${NC}"
echo -e "${BLUE}════════════════════════════════════════════════════════════${NC}"
