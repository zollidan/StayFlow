.PHONY: up down reset logs test e2e frontend-install frontend-check frontend-build frontend-dev fmt vet build

up:
	docker compose up -d --build --wait

down:
	docker compose down

reset:
	docker compose down -v

logs:
	docker compose logs -f

test:
	go test ./...

e2e:
	go run ./tests/e2e

frontend-install:
	cd frontend && npm ci

frontend-check:
	cd frontend && npm run typecheck && npm run lint

frontend-build:
	cd frontend && npm run build

frontend-dev:
	cd frontend && npm run dev

fmt:
	gofmt -w .

vet:
	go vet ./...

build:
	go build ./...
