# ════════════════════════════════════════════════════════════════════════
# Dockerfile — Multi-stage build (Java 25)
#
# WHY MULTI-STAGE?
#   Stage 1 (builder): Uses full JDK + Maven to compile the code
#   Stage 2 (runtime): Uses only JRE to run the compiled JAR
#
#   Result: Final image is ~200MB instead of ~600MB
#   - No compiler tools in production (smaller attack surface)
#   - Faster image pulls from registry
#   - Less storage cost
#
# BUILD COMMAND (run from project root):
#   eval $(minikube docker-env)   ← point Docker CLI at minikube's daemon
#   docker build -t student-portal:1.0.0 .
# ════════════════════════════════════════════════════════════════════════

# ── Stage 1: Build ────────────────────────────────────────────────────
FROM eclipse-temurin:25-jdk-alpine AS builder

WORKDIR /build

# Copy pom.xml first — Docker layer caches dependency downloads.
# Dependencies are only re-downloaded when pom.xml changes, not every build.
COPY pom.xml .
COPY mvnw .
COPY .mvn .mvn

# Download all dependencies (cached layer — speeds up iterative builds)
RUN ./mvnw dependency:go-offline -B 2>/dev/null || true

# Copy source code and build the fat JAR
COPY src ./src
RUN ./mvnw package -DskipTests -B -q

# ── Stage 2: Runtime ──────────────────────────────────────────────────
FROM eclipse-temurin:25-jre-alpine

WORKDIR /app

# Create non-root user for security
# Running as root inside a container is a security risk
RUN addgroup -S appgroup && adduser -S appuser -G appgroup

# Create the /data directory for H2 database file and set permissions
RUN mkdir -p /data && chown appuser:appgroup /data

# Switch to non-root user
USER appuser

# Copy only the compiled JAR from the builder stage
COPY --from=builder /build/target/student-portal-1.0.0.jar app.jar

# Declare the port our app listens on (informational — not a firewall rule)
EXPOSE 8080

# JVM flags passed as JAVA_OPTS (overridden by ConfigMap in K8s)
ENV JAVA_OPTS="-XX:MaxRAMPercentage=75.0 -XX:+UseContainerSupport"

# Health check for plain Docker (K8s uses its own probes)
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s --retries=3 \
  CMD wget -q --spider http://localhost:8080/actuator/health || exit 1

# Run the application
ENTRYPOINT ["sh", "-c", "java $JAVA_OPTS -jar app.jar"]
