# Builds the browser part and the server, and packs both into a small image without a compiler.
# Usage, from the root folder: docker build --file Examples/Orders/Dockerfile --tag orders .
FROM swift:6.4.4-noble@sha256:bebbd782deedca01bba833c13bc9c59fdedfe021d6ef297d257e2ea316998a64 AS build
RUN swift sdk install \
  https://download.swift.org/swift-6.4.4-release/wasm-sdk/swift-6.4.4-RELEASE/swift-6.4.4-RELEASE_wasm.artifactbundle.tar.gz \
  --checksum 01e9c7af493f398d545050d5279901fff0fd9f3d0bd2fb345fd5ea862063a734
WORKDIR /source
COPY . .
RUN Scripts/build-web.sh Examples/Orders OrdersClient embedded
RUN swift build --package-path Examples/Orders --product OrdersServer --configuration release --static-swift-stdlib \
  && cp "$(swift build --package-path Examples/Orders --configuration release --show-bin-path)/OrdersServer" /OrdersServer

FROM ubuntu:24.04@sha256:541f4bc68ba6724c7bbf055e3f8e9fd1be134f690a5521a22e7904249ed82f09
# For encrypted connections to a database.
COPY --from=build /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=build /OrdersServer /application/OrdersServer
COPY --from=build /source/Examples/Orders/dist/OrdersClient-embedded /application/web
# A number instead of a name, so that systems which refuse root can check it.
USER 10001:10001
ENV HOST=0.0.0.0 PORT=8080 WEB_FILES=/application/web
EXPOSE 8080
ENTRYPOINT ["/application/OrdersServer"]
