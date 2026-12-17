# syntax=docker/dockerfile:1
# Contexto de build limitado ao diretório api/.
FROM clojure:temurin-21-tools-deps-1.12.8.1686-noble AS dependencies
WORKDIR /build
COPY deps.edn ./
# Alterar o código não invalida a resolução de dependências.
RUN mkdir lib && clojure -Srepro -Spath > classpath.txt \
    && tr ':' '\n' < classpath.txt | grep '\.jar$' | xargs cp -t lib/

FROM eclipse-temurin:21.0.13.1_2-jre-noble AS application
WORKDIR /srv/api
ENV CLASSPATH="src:resources:lib/*" \
    JAVA_TOOL_OPTIONS="-XX:+UseContainerSupport -XX:InitialRAMPercentage=10 -XX:MaxRAMPercentage=60 -XX:+ExitOnOutOfMemoryError -Duser.timezone=UTC"
COPY --from=dependencies /build/lib/ ./lib/
COPY resources/ ./resources/
COPY src/ ./src/
USER 10001:10001
ENTRYPOINT []
STOPSIGNAL SIGTERM

FROM application AS tests
ENV CLASSPATH="test:src:resources:lib/*"
COPY test/ ./test/
CMD ["java", "clojure.main", "-m", "app.runner"]

FROM application AS runtime
EXPOSE 8080
CMD ["java", "clojure.main", "-m", "app.main"]
