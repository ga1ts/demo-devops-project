# ─── Stage 1: Build ───────────────────────────────────────────────────────────
FROM maven:3.9.15-eclipse-temurin-26 AS builder

WORKDIR /build

# Сначала копируем только pom.xml — Docker кэширует слой зависимостей
# Зависимости перекачиваются только при изменении pom.xml, не исходников
COPY pom.xml .
RUN mvn dependency:go-offline -q

# Копируем исходники и собираем
COPY src ./src
RUN mvn package -DskipTests -q

# ─── Stage 2: Extract layers (Spring Boot Layertools) ─────────────────────────
FROM eclipse-temurin:21-jre AS extractor

WORKDIR /build
COPY --from=builder /build/target/*.jar app.jar
RUN java -Djarmode=layertools -jar app.jar extract

# ─── Stage 3: Runtime ─────────────────────────────────────────────────────────
FROM eclipse-temurin:21-jre

# Создаём непривилегированного пользователя
RUN groupadd --system appgroup && useradd --system --gid appgroup appuser

WORKDIR /app

# Копируем слои в порядке от редко меняемых к часто меняемым
# Это максимизирует использование Docker layer cache
COPY --from=extractor /build/dependencies/ ./
COPY --from=extractor /build/spring-boot-loader/ ./
COPY --from=extractor /build/snapshot-dependencies/ ./
COPY --from=extractor /build/application/ ./

# Права только для appuser
RUN chown -R appuser:appgroup /app

USER appuser

EXPOSE 8080

# Graceful shutdown — JVM получит SIGTERM и завершится корректно
STOPSIGNAL SIGTERM

# JVM флаги:
# -XX:+UseContainerSupport      — корректное определение CPU/RAM в контейнере
# -XX:MaxRAMPercentage=75.0     — JVM heap = 75% от лимита памяти пода
# -Djava.security.egd           — быстрая генерация случайных чисел в контейнере
ENTRYPOINT ["java", \
  "-XX:+UseContainerSupport", \
  "-XX:MaxRAMPercentage=75.0", \
  "-Djava.security.egd=file:/dev/./urandom", \
  "org.springframework.boot.loader.launch.JarLauncher"]
