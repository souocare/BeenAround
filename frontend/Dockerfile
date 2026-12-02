# ============================================================
# BeenAround — Flutter Web build
# ============================================================

FROM debian:bookworm-slim AS builder

ARG FLUTTER_VERSION=3.44.8

ENV DEBIAN_FRONTEND=noninteractive \
    FLUTTER_HOME=/opt/flutter \
    PATH="/opt/flutter/bin:${PATH}" \
    CI=true

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        git \
        unzip \
        xz-utils \
        zip \
        libglu1-mesa \
    && rm -rf /var/lib/apt/lists/*

RUN git clone \
    --depth 1 \
    --branch "${FLUTTER_VERSION}" \
    https://github.com/flutter/flutter.git \
    "${FLUTTER_HOME}"

RUN flutter config --no-analytics \
    && flutter precache --web

WORKDIR /app

COPY pubspec.yaml pubspec.lock ./

RUN flutter pub get --enforce-lockfile

COPY . .

RUN flutter build web \
    --release \
    --no-pub \
    --no-web-resources-cdn


# ============================================================
# Nginx runtime
# ============================================================

FROM nginx:stable-alpine AS runtime

COPY nginx.conf /etc/nginx/conf.d/default.conf

COPY --from=builder /app/build/web/ /usr/share/nginx/html/

EXPOSE 80