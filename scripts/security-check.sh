#!/usr/bin/env bash
#
# security-check.sh — auditoría de seguridad rápida del backend (Maven).
#
# Equivalente a `pnpm security` de los frontends: construye el JAR una sola vez,
# genera el SBOM CycloneDX con Syft y lo comparte entre los tres scanners de
# repositorio (OSV Scanner, Trivy y Grype), igual que el workflow `sca.yml`.
# Escanear el SBOM evita que las herramientas resuelvan dependencias contra
# Maven Central (429) y garantiza el mismo inventario que en CI.
# OWASP Dependency-Check no se ejecuta aquí (es lento y depende de NVD); corre en
# el workflow `owasp-dependency-check-maven.yml` (schedule semanal + dispatch).
#
# Uso: ./scripts/security-check.sh
# Salida: 0 si no hay herramientas fallando por infraestructura; los hallazgos se
# reportan por pantalla (OSV/Trivy/Grype salen con código !=0 si encuentran vulnerabilidades).
# Excepción: 1 si Syft/Grype locales no coinciden con .sca-tools.env, porque el
# veredicto dejaría de ser comparable con el de CI.

set -uo pipefail

# Se pone a 1 si las versiones locales de Syft/Grype no coinciden con .sca-tools.env.
SCA_PARITY_FAILED=0
# Se pone a 1 si no hay SBOM: los scanners que dependen de él se omiten.
SBOM_READY=0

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

# 1. Build del JAR + SBOM (fuente única de los tres scanners)
print_section "1️⃣  Build del JAR + SBOM (Syft)"

if [ -f .sca-tools.env ]; then
    # shellcheck disable=SC1091
    . ./.sca-tools.env
fi

if command -v syft &> /dev/null; then
    SYFT_LOCAL="$(syft version 2>/dev/null | awk '/^Version:/{print $2}')"
    echo "  Syft:  ${SYFT_LOCAL} (esperado ${SYFT_VERSION:-?})"
    if [ "${SYFT_LOCAL}" != "${SYFT_VERSION:-$SYFT_LOCAL}" ]; then
        echo -e "${RED}❌ Versión local de Syft distinta de .sca-tools.env: el veredicto no es comparable con CI${NC}"
        SCA_PARITY_FAILED=1
    fi

    if [ -x ./mvnw ]; then
        echo -e "${BLUE}📦 Construyendo el JAR (mvn package -DskipTests)...${NC}"
        ./mvnw -q -B package -DskipTests || echo -e "${YELLOW}⚠️  El build del JAR falló; se reutilizará el JAR existente si lo hay${NC}"
    fi

    if [ -f target/backend.jar ]; then
        if syft "file:target/backend.jar" -o cyclonedx-json -q > sbom.cdx.json 2>/dev/null; then
            echo "  SBOM: sbom.cdx.json ($(jq -r '.components | length' sbom.cdx.json 2>/dev/null || echo '?') componentes)"
            SBOM_READY=1
        else
            echo -e "${RED}❌ Syft no pudo generar el SBOM${NC}"
        fi
    else
        echo -e "${YELLOW}⚠️  target/backend.jar no existe. Construye el JAR con: ./mvnw -B package -DskipTests${NC}"
    fi
else
    echo -e "${YELLOW}⚠️  syft no instalado. Ver https://oss.anchore.com/docs/installation/${NC}"
fi

# 2. OSV Scanner (sobre el SBOM, sin resolución remota de Maven)
print_section "2️⃣  OSV Scanner (SBOM)"

if ! command -v osv-scanner &> /dev/null; then
    echo -e "${YELLOW}⚠️  osv-scanner no instalado. Instalación: https://google.github.io/osv-scanner/ (o vía 'go install github.com/google/osv-scanner/v2/cmd/osv-scanner@latest')${NC}"
elif [ "${SBOM_READY}" -ne 1 ]; then
    echo -e "${YELLOW}⚠️  Sin SBOM: se omite OSV Scanner${NC}"
else
    # `-L` escanea el SBOM CycloneDX (el flag largo `--sbom` está deprecado en v2.x).
    # `--config` aplica las excepciones auditadas (osv-scanner.toml).
    if osv-scanner scan source -L sbom.cdx.json --config=osv-scanner.toml --format=table 2>&1; then
        echo -e "${GREEN}✅ OSV Scanner: sin vulnerabilidades${NC}"
    else
        echo -e "${RED}❌ OSV Scanner: vulnerabilidades detectadas (ver arriba)${NC}"
    fi
fi

# 3. Trivy (vulnerabilidades del SBOM + secretos informativos)
print_section "3️⃣  Trivy (SBOM + secrets)"

if ! command -v trivy &> /dev/null; then
    echo -e "${YELLOW}⚠️  trivy no instalado. Instalación: https://aquasecurity.github.io/trivy/ (o './scripts/install-trivy.sh' desde el monorepo)${NC}"
else
    if [ "${SBOM_READY}" -eq 1 ]; then
        # Mismo gate que CI: CRITICAL/HIGH con parche.
        if trivy sbom --offline-scan --scanners vuln --severity CRITICAL,HIGH --ignore-unfixed sbom.cdx.json 2>&1; then
            echo -e "${GREEN}✅ Trivy: sin vulnerabilidades CRITICAL/HIGH fijables${NC}"
        else
            echo -e "${RED}❌ Trivy: vulnerabilidades detectadas (ver arriba)${NC}"
        fi
    else
        echo -e "${YELLOW}⚠️  Sin SBOM: se omite el escaneo de vulnerabilidades de Trivy${NC}"
    fi

    # Paridad con CI (`trivy fs --scanners secret`): informativo. `--offline-scan`
    # evita que el parser de `pom.xml` resuelva dependencias contra Maven Central
    # (429); la cobertura de secretos no lo necesita.
    echo -e "${BLUE}🔍 Secretos (informativo)...${NC}"
    trivy fs --scanners secret --offline-scan --quiet . 2>&1 || echo -e "${YELLOW}⚠️  El escaneo de secretos no terminó correctamente${NC}"
fi

# 4. Grype (gate de vulnerabilidades sobre el mismo SBOM)
print_section "4️⃣  Grype (SBOM del JAR)"

if ! command -v grype &> /dev/null; then
    echo -e "${YELLOW}⚠️  grype no instalado. Ver https://oss.anchore.com/docs/installation/${NC}"
elif [ "${SBOM_READY}" -ne 1 ]; then
    echo -e "${YELLOW}⚠️  Sin SBOM: se omite Grype${NC}"
else
    GRYPE_LOCAL="$(grype version 2>/dev/null | awk '/^Version:/{print $2}')"
    echo "  Grype: ${GRYPE_LOCAL} (esperado ${GRYPE_VERSION:-?})"
    if [ "${GRYPE_LOCAL}" != "${GRYPE_VERSION:-$GRYPE_LOCAL}" ]; then
        echo -e "${RED}❌ Versión local de Grype distinta de .sca-tools.env: el veredicto no es comparable con CI${NC}"
        SCA_PARITY_FAILED=1
    fi

    if grype "sbom:sbom.cdx.json" --config .grype.yaml --only-fixed --fail-on high -q; then
        echo -e "${GREEN}✅ Grype: sin CRITICAL/HIGH fijables${NC}"
    else
        echo -e "${RED}❌ Grype: CRITICAL/HIGH fijables detectados${NC}"
    fi
fi

# 5. Advisories aceptados
print_section "5️⃣  Advisories aceptados (revisión de parche publicado)"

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
