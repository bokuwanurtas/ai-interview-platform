FROM eclipse-temurin:21.0.11_10-jdk AS build
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends unzip
COPY .mvn .mvn
COPY mvnw pom.xml ./
COPY src src
RUN --mount=type=cache,target=/root/.m2 sh mvnw -B -ntp package

FROM eclipse-temurin:21.0.11_10-jre
WORKDIR /app
COPY --from=build /app/target/interview-platform-0.1.0.jar app.jar
ENV SERVER_ADDRESS=0.0.0.0
USER 10001:10001
ENTRYPOINT ["java", "-jar", "app.jar"]
