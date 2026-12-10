FROM docker.io/eclipse-temurin:21-jre@sha256:d77e090ae1f6970c047b443c6f0a6c1358b0426d44432bb5a7753408cd43de0d

# Parches de seguridad del sistema operativo (Ubuntu 26.04).
#
# El FROM fija versión + digest para que el build sea reproducible, pero la
# imagen oficial de Eclipse Temurin se reconstruye a su ritmo: el digest fijado
# puede quedar por detrás del archivo de Ubuntu y arrastrar paquetes con
# parche publicado (p. ej. libc6 2.43-2ubuntu2.7 frente a 2.43-2ubuntu2.8 por
# CVE-2026-136270, High, que tumbó el gate del release 0.7.8). El gate SCA
# (`only-fixed: true`) falla en cuanto ocurre, así que aplicamos aquí la
# actualización del snapshot de Ubuntu en cada build. No fijamos versiones
# exactas a propósito: cuando Ubuntu sustituya un paquete, el build seguiría
# funcionando.
RUN apt-get update \
 && apt-get upgrade -y \
 && rm -rf /var/lib/apt/lists/*

# Build arguments
ARG VERSION=0.0.0
ARG JAR_FILE=target/backend.jar
ARG USER=appuser
ARG UID=1001
ARG GID=1001

# Set metadata labels
LABEL org.opencontainers.image.title="TFG UNIR Backend"
LABEL org.opencontainers.image.version="${VERSION}"
LABEL org.opencontainers.image.description="Backend API for TFG UNIR"
LABEL org.opencontainers.image.vendor="TFG UNIR"
LABEL org.opencontainers.image.licenses="MIT"

# Create non-root user
RUN groupadd -g $GID $USER && \
    useradd -u $UID -g $GID -s /bin/false $USER

# Set working directory
WORKDIR /app

# Copy application jar
COPY $JAR_FILE app.jar

# Set ownership
RUN chown -R $USER:$USER /app

# Switch to non-root user
USER $USER

# JVM optimization flags
ENV JAVA_OPTS="-Xmx512m -Xms256m -XX:+UseG1GC -XX:MaxGCPauseMillis=200"

# Expose application port
EXPOSE 8080

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider http://localhost:8080/actuator/health || exit 1

# Entrypoint con exec para propagar señales SIGTERM directamente a la JVM,
# habilitando el graceful shutdown de Spring Boot.
COPY --chown=$USER:$USER docker-entrypoint.sh /app/docker-entrypoint.sh
RUN chmod +x /app/docker-entrypoint.sh
ENTRYPOINT ["/app/docker-entrypoint.sh"]
