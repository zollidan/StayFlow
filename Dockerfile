# syntax=docker/dockerfile:1

# 1. React SPA (Vite + TypeScript) — built only for the gateway target.
FROM node:22-alpine AS frontend
WORKDIR /app/frontend
COPY frontend/package.json frontend/package-lock.json ./
RUN npm ci
COPY frontend/ ./
RUN npm run build

# 2. Go service binary. ARG SERVICE selects one of cmd/*.
FROM golang:1.27-alpine AS go-build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download
COPY . .
ARG SERVICE
RUN test -n "$SERVICE" && CGO_ENABLED=0 GOOS=linux go build -trimpath -ldflags="-s -w" -o /out/app ./cmd/${SERVICE}

# 3. Minimal runtime for backend microservices.
FROM alpine:3.22 AS runtime
# The base image already includes ca-certificates-bundle.
RUN addgroup -S app && adduser -S -G app app
COPY --from=go-build /out/app /app/app
USER app
ENTRYPOINT ["/app/app"]

# 4. Gateway image additionally contains the compiled React SPA.
FROM runtime AS gateway
COPY --from=frontend /app/frontend/dist /app/web
ENV WEB_DIR=/app/web
