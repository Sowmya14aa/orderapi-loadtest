# Simple multi-stage Dockerfile for deploying the Spring Boot Order Search API
FROM maven:3.9.9-eclipse-temurin-21 AS build
WORKDIR /app
COPY pom.xml .
COPY src ./src
RUN mvn -B package -DskipTests

FROM eclipse-temurin:21-jre
WORKDIR /app
COPY --from=build /app/target/orderapi-loadtest-1.0.0.jar app.jar
EXPOSE 8085
# Set DB_URL, DB_USER, DB_PASSWORD, and SERVER_PORT as environment variables
ENTRYPOINT ["java", "-jar", "app.jar"]
