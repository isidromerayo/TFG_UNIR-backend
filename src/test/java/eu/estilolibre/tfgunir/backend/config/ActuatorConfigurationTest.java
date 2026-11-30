package eu.estilolibre.tfgunir.backend.config;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.io.Reader;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Properties;

import org.junit.jupiter.api.Test;

/**
 * Contrato de configuración de Actuator (hallazgo H-3 del informe
 * {@code docs/security/informe-security-review-2026-11-06.md} y el issue de Aikido
 * "Spring Boot Actuator endpoints are publicly exposed" del 30-11-2026).
 *
 * <p>La página de estado pública consume {@code /actuator/info} y el HEALTHCHECK de
 * Docker {@code /actuator/health}: ambos endpoints deben seguir accesibles sin token,
 * pero sin exponer detalles operativos. El resto de endpoints (metrics) exige token
 * según la política deny-by-default de {@code WebSecurityConfig}; aquí se fija que la
 * exposición web y el contenido del info sigan minimizados.</p>
 *
 * <p>Como en los IT el {@code application.properties} de test se impone al de
 * producción, la verificación se hace sobre el fichero versionado (mismo patrón que
 * {@link SecretsConfigurationTest}).</p>
 */
class ActuatorConfigurationTest {

    private static final Path MAIN_PROPERTIES = Path.of("src/main/resources/application.properties");

    @Test
    void infoNoPublicaJvmNiSistemaOperativo() throws IOException {
        Properties properties = load(MAIN_PROPERTIES);

        assertThat(properties.getProperty("management.info.java.enabled"))
                .as("la fingerprint del JVM no debe publicarse en /actuator/info")
                .isEqualTo("false");
        assertThat(properties.getProperty("management.info.os.enabled"))
                .as("la fingerprint del SO no debe publicarse en /actuator/info")
                .isEqualTo("false");
    }

    @Test
    void gitInfoEnModoSimple() throws IOException {
        Properties properties = load(MAIN_PROPERTIES);

        // mode=full publica mensaje y autor del commit; la página de estado solo
        // necesita branch, commit id y build time (simple).
        assertThat(properties.getProperty("management.info.git.mode"))
                .as("el info de git no debe exponer el contenido de los commits")
                .isEqualTo("simple");
    }

    @Test
    void healthPublicoSoloDevuelveEstadoSinComponentes() throws IOException {
        Properties properties = load(MAIN_PROPERTIES);

        assertThat(properties.getProperty("management.endpoint.health.show-details"))
                .as("los componentes de salud (DB, discos) exigen autenticación")
                .isEqualTo("when-authorized");
    }

    @Test
    void exposicionWebLimitadaAHealthInfoMetrics() throws IOException {
        Properties properties = load(MAIN_PROPERTIES);

        String include = properties.getProperty("management.endpoints.web.exposure.include");
        assertThat(include).isNotNull();
        assertThat(include.split(","))
                .as("solo health/info/metrics: env, beans, configprops, heapdump prohibidos")
                .containsExactlyInAnyOrder("health", "info", "metrics");
    }

    private Properties load(Path path) throws IOException {
        Properties properties = new Properties();
        try (Reader reader = Files.newBufferedReader(path, StandardCharsets.UTF_8)) {
            properties.load(reader);
        }
        return properties;
    }
}
