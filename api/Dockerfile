ARG TEMURIN_JDK_TAG=17
# The api-v3 crate declares its minimum Rust version (rust-version in api-v3/Cargo.toml).
# Track the latest stable 1.x so the build keeps working when upstream raises it.
ARG RUST_TAG=1-bookworm

# Fetch the requested backend source once, shared by the Scala and Rust build stages.
FROM docker.io/library/eclipse-temurin:${TEMURIN_JDK_TAG} AS source

ARG CACHEBUST=1
ARG GIT="maproulette/maproulette-backend"
ARG VERSION="LATEST"

RUN \
  apt-get update && \
  apt-get install --no-install-recommends -y git

RUN \
    echo "${GIT}" && \
    echo "${CACHEBUST}" && \
    echo "${VERSION}" && \
    if [ "${VERSION}" = "LATEST" ]; then \
        git clone --depth 1 https://github.com/${GIT}.git /maproulette-api ; \
    else \
        git clone --depth 1 --branch ${VERSION} https://github.com/${GIT}.git /maproulette-api ; \
    fi && \
    echo "\n\nFETCHED API VERSION=${VERSION} COMMIT=$(git -C /maproulette-api rev-parse HEAD)\n\n"


# Build the Scala (Play) API, which serves /api/v2/
FROM docker.io/library/eclipse-temurin:${TEMURIN_JDK_TAG} AS builder

ARG SBT_VERSION=1.9.9

# sbt refuses to run from the root directory
WORKDIR /working

# This is based on mozilla docker-sbt https://github.com/mozilla/docker-sbt/blob/main/Dockerfile
# Install sbt
RUN \
  curl -L -o sbt-$SBT_VERSION.deb https://repo.scala-sbt.org/scalasbt/debian/sbt-$SBT_VERSION.deb && \
  dpkg -i sbt-$SBT_VERSION.deb && \
  rm sbt-$SBT_VERSION.deb && \
  apt-get update && \
  apt-get install --no-install-recommends -y git sbt unzip && \
  sbt sbtVersion

COPY --from=source /maproulette-api /maproulette-api
WORKDIR /maproulette-api
RUN \
    sbt evicted && \
    sbt clean compile dist && \
    unzip -d / target/universal/MapRouletteAPI.zip


# Build the Rust API (api-v3), which serves /api/v3/, as a static musl binary.
# Mirrors the "build" job in the backend's .github/workflows/api-v3.yml.
FROM docker.io/library/rust:${RUST_TAG} AS v3-builder

RUN \
  apt-get update && \
  apt-get install --no-install-recommends -y musl-tools && \
  rm -rf /var/lib/apt/lists/* && \
  rustup target add "$(uname -m)-unknown-linux-musl"

COPY --from=source /maproulette-api /maproulette-api
WORKDIR /maproulette-api/api-v3
# Use the query metadata committed in api-v3/.sqlx/ instead of a live database
ENV SQLX_OFFLINE=true
RUN \
  target="$(uname -m)-unknown-linux-musl" && \
  cargo build --release --locked --target "$target" && \
  cp "target/$target/release/maproulette-backend" /maproulette-api-v3 && \
  out=$(/maproulette-api-v3 2>&1 || true) && \
  echo "$out" | grep -q "DATABASE_URL must be set"


FROM docker.io/library/eclipse-temurin:${TEMURIN_JDK_TAG}

# Runtime image needs to have the most up-to-date patches
RUN \
    apt-get update && \
    DEBIAN_FRONTEND=noninteractive apt-get upgrade -y && \
    rm -rf /var/lib/apt/lists/*
RUN \
    groupadd -g 1001 maproulette && \
    useradd --uid 1001 --gid 1001 --groups 0 --create-home --home-dir /MapRouletteAPI maproulette && \
    chmod 0775 /MapRouletteAPI && \
    chown -R 1001:0 /MapRouletteAPI

COPY --from=builder --chown=1001:0 /MapRouletteAPI /MapRouletteAPI
COPY --from=v3-builder /maproulette-api-v3 /usr/local/bin/maproulette-api-v3
USER maproulette
WORKDIR /MapRouletteAPI

COPY --chown=1001:0 setupServer.sh /MapRouletteAPI/setupServer.sh
COPY --chown=1001:0 application-overrides.conf /MapRouletteAPI/conf/application-overrides.conf
COPY --chown=1001:0 api-v3.env /MapRouletteAPI/conf/api-v3.env

# 9000: Scala API (/api/v2/), 9001: Rust API (/api/v3/)
EXPOSE 9000 9001

ENTRYPOINT ["./setupServer.sh"]
