package gateway

import (
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func newRecorder() *httptest.ResponseRecorder { return httptest.NewRecorder() }

func newRequest(method, target string) *http.Request {
	return httptest.NewRequest(method, target, nil)
}

type upstreamCall struct {
	name string
	path string
}

func fakeUpstreamResponse(req *http.Request, body string) *http.Response {
	header := make(http.Header)
	header.Set("Content-Type", "application/json")
	return &http.Response{
		StatusCode: http.StatusOK,
		Header:     header,
		Body:       io.NopCloser(strings.NewReader(body)),
		Request:    req,
	}
}

func newTestWebDir(t *testing.T) string {
	t.Helper()
	dir := t.TempDir()
	if err := os.MkdirAll(filepath.Join(dir, "assets"), 0o755); err != nil {
		t.Fatal(err)
	}
	files := map[string]string{
		"index.html":       `<!doctype html><html><body><div id="root">StayFlow</div><script src="/assets/app.js"></script></body></html>`,
		"assets/app.js":    `console.log("StayFlow app")`,
		"assets/style.css": `body{color:red}`,
		"favicon.svg":      `<svg xmlns="http://www.w3.org/2000/svg"></svg>`,
	}
	for name, content := range files {
		if err := os.WriteFile(filepath.Join(dir, filepath.FromSlash(name)), []byte(content), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	return dir
}

// TestGatewayRoutesAndHidesInternalEndpoints uses an in-process RoundTripper
// instead of real TCP listeners, so the routing tests stay fast and hermetic.
func TestGatewayRoutesAndHidesInternalEndpoints(t *testing.T) {
	var calls []upstreamCall
	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	gw, err := New(Config{
		IdentityURL: "http://identity.test",
		CatalogURL:  "http://catalog.test",
		BookingsURL: "http://bookings.test",
		PaymentsURL: "http://payments.test",
		SupportURL:  "http://support.test",
		WebDir:      newTestWebDir(t),
	}, logger)
	if err != nil {
		t.Fatalf("new gateway: %v", err)
	}
	for name, up := range gw.upstreams {
		upstreamName := name
		up.proxy.Transport = roundTripFunc(func(req *http.Request) (*http.Response, error) {
			calls = append(calls, upstreamCall{name: upstreamName, path: req.URL.Path})
			if upstreamName == "identity" {
				return fakeUpstreamResponse(req, `{"access_token":"token"}`), nil
			}
			return fakeUpstreamResponse(req, `{"status":"ok"}`), nil
		})
	}
	handler := gw.Handler()

	t.Run("routes auth request", func(t *testing.T) {
		calls = nil
		rec := newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodPost, "/api/auth/login"))
		if rec.Code != http.StatusOK {
			t.Fatalf("got status %d, body=%s", rec.Code, rec.Body.String())
		}
		if len(calls) != 1 || calls[0].name != "identity" || calls[0].path != "/api/auth/login" {
			t.Fatalf("unexpected upstream calls: %+v", calls)
		}
	})

	t.Run("routes cities to catalog", func(t *testing.T) {
		calls = nil
		rec := newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodGet, "/api/cities?q=%D0%9A%D0%B0%D0%B7"))
		if rec.Code != http.StatusOK || len(calls) != 1 || calls[0].name != "catalog" || calls[0].path != "/api/cities" {
			t.Fatalf("status=%d calls=%+v", rec.Code, calls)
		}
	})

	t.Run("rewrites payment webhook path", func(t *testing.T) {
		calls = nil
		rec := newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodPost, "/api/webhooks/payments"))
		if rec.Code != http.StatusOK || len(calls) != 1 || calls[0].name != "payments" || calls[0].path != "/webhooks/payments" {
			t.Fatalf("status=%d calls=%+v", rec.Code, calls)
		}
	})

	t.Run("internal endpoint is never proxied", func(t *testing.T) {
		calls = nil
		rec := newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodGet, "/internal/users/1"))
		if rec.Code != http.StatusNotFound || len(calls) != 0 {
			t.Fatalf("got status %d, calls=%+v", rec.Code, calls)
		}
	})

	t.Run("unknown API route returns json 404", func(t *testing.T) {
		calls = nil
		rec := newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodGet, "/api/unknown"))
		if rec.Code != http.StatusNotFound || len(calls) != 0 {
			t.Fatalf("got status %d, calls=%+v", rec.Code, calls)
		}
	})

	t.Run("serves built SPA and assets without proxying", func(t *testing.T) {
		calls = nil
		rec := newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodGet, "/"))
		if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "StayFlow") || !strings.Contains(rec.Body.String(), "/assets/app.js") {
			t.Fatalf("unexpected index response: status=%d body=%s", rec.Code, rec.Body.String())
		}
		if ct := rec.Header().Get("Content-Type"); !strings.HasPrefix(ct, "text/html") {
			t.Fatalf("unexpected index content-type: %q", ct)
		}

		rec = newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodGet, "/assets/app.js"))
		if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "StayFlow") {
			t.Fatalf("unexpected app.js response: status=%d", rec.Code)
		}
		if cache := rec.Header().Get("Cache-Control"); !strings.Contains(cache, "immutable") {
			t.Fatalf("hashed assets should be cached as immutable, got %q", cache)
		}

		rec = newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodGet, "/favicon.svg"))
		if rec.Code != http.StatusOK || rec.Header().Get("Content-Type") != "image/svg+xml" {
			t.Fatalf("unexpected favicon response: status=%d ct=%q", rec.Code, rec.Header().Get("Content-Type"))
		}

		rec = newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodGet, "/assets/missing.js"))
		if rec.Code != http.StatusNotFound {
			t.Fatalf("missing asset: got %d, want 404", rec.Code)
		}

		rec = newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodGet, "/some/client/route"))
		if rec.Code != http.StatusOK || !strings.Contains(rec.Body.String(), "StayFlow") {
			t.Fatalf("SPA fallback failed: status=%d", rec.Code)
		}

		rec = newRecorder()
		handler.ServeHTTP(rec, newRequest(http.MethodPost, "/"))
		if rec.Code != http.StatusNotFound {
			t.Fatalf("POST / should be 404, got %d", rec.Code)
		}

		if len(calls) != 0 {
			t.Fatalf("static requests must not be proxied, got calls=%+v", calls)
		}
	})

	t.Run("requires built web directory", func(t *testing.T) {
		if _, err := New(Config{WebDir: filepath.Join(t.TempDir(), "missing")}, logger); err == nil {
			t.Fatal("expected New to fail when WEB_DIR has no index.html")
		}
	})
}
