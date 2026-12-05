# One image: the screens (egui, WebAssembly) served by the backend at /, the API at /api.

# Stage 1: build the screens to static files with trunk.
FROM rust:1.95.0-slim-bookworm AS screens
ARG TRUNK_VERSION=0.22.2
# Must match the wasm-bindgen crate in screens/Cargo.lock.
ARG WASM_BINDGEN_VERSION=0.2.130
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates \
 && rm -rf /var/lib/apt/lists/* \
 && rustup target add wasm32-unknown-unknown \
 && curl -fsSL "https://github.com/trunk-rs/trunk/releases/download/v${TRUNK_VERSION}/trunk-$(uname -m)-unknown-linux-musl.tar.gz" \
    | tar -xz -C /usr/local/bin \
 && cargo install --locked wasm-bindgen-cli --version "${WASM_BINDGEN_VERSION}"
WORKDIR /src/screens
COPY screens/ ./
RUN trunk build --release --dist /out

# Stage 2: the backend.
FROM python:3.12.8-slim-bookworm
WORKDIR /app
COPY backend/ backend/
RUN pip install --no-cache-dir ./backend && rm -rf backend
COPY --from=screens /out /app/screens
RUN mkdir /data && chown nobody /data
ENV CADPOSE_DB=/data/cadpose.db \
    CADPOSE_SCREENS=/app/screens
VOLUME /data
EXPOSE 8000
USER nobody
# Builds the demo database on first start, then serves.
CMD ["sh", "-c", "[ -f \"$CADPOSE_DB\" ] || python -m cadpose.seed \"$CADPOSE_DB\"; exec uvicorn --factory cadpose.api:from_env --host 0.0.0.0 --port 8000"]
