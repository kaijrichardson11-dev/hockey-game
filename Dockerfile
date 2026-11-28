# Builds the web app and the server, for a Render web service.
FROM debian:bookworm-slim AS build
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git unzip xz-utils
# Keep in step with the Flutter version used for development.
RUN git clone --depth 1 --branch 3.50.1 https://github.com/flutter/flutter.git /flutter
ENV PATH="/flutter/bin:${PATH}"
# Hosted builders such as Render's cannot give unpacked files their original
# owner, which makes tar fail while Flutter unpacks its downloads.
ENV TAR_OPTIONS="--no-same-owner"
RUN flutter config --no-analytics --enable-web && flutter precache --web

WORKDIR /src
COPY . .
RUN flutter pub get && flutter build web --release --no-web-resources-cdn
# "dart build cli" also bundles the SQLite library the server needs.
RUN cd server && dart pub get && dart build cli --target bin/server.dart --output /out

FROM debian:bookworm-slim
WORKDIR /app
COPY --from=build /out/bundle ./
COPY --from=build /src/build/web ./web
RUN useradd --system hockey && mkdir data && chown hockey data
USER hockey

# Render sets PORT and puts its HTTPS proxy in front. On the free plan, data is
# lost whenever the service sleeps, restarts or redeploys. Never add --dev.
CMD ["sh", "-c", "exec ./bin/server --host 0.0.0.0 --port ${PORT:-10000} --data /app/data --web /app/web --client-ip-header true-client-ip"]
