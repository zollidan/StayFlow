// Package gateway implements the public API gateway. It does not contain
// business logic: it routes /api/* requests to the owning microservice,
// hides /internal/* endpoints and normalises transport-level concerns.
package gateway

import (
	"fmt"
	"io"
	"io/fs"
	"log"
	"log/slog"
	"net"
	"net/http"
	"net/http/httputil"
	"net/url"
	"strings"
	"time"

	"stayflow/internal/platform/httpx"
)

type Config struct {
	IdentityURL string
	CatalogURL  string
	BookingsURL string
	PaymentsURL string
	SupportURL  string
	WebDir      string
}

type upstream struct {
	name  string
	proxy *httputil.ReverseProxy
}

type Gateway struct {
	logger    *slog.Logger
	upstreams map[string]*upstream
	webFS     fs.FS
}

func New(cfg Config, logger *slog.Logger) (*Gateway, error) {
	webFS, err := openWebFS(cfg.WebDir)
	if err != nil {
		return nil, fmt.Errorf("gateway web dir: %w", err)
	}
	raw := map[string]string{
		"identity": cfg.IdentityURL,
		"catalog":  cfg.CatalogURL,
		"bookings": cfg.BookingsURL,
		"payments": cfg.PaymentsURL,
		"support":  cfg.SupportURL,
	}
	g := &Gateway{logger: logger, webFS: webFS, upstreams: make(map[string]*upstream, len(raw))}
	for name, address := range raw {
		target, err := url.Parse(strings.TrimSpace(address))
		if err != nil || target.Scheme == "" || target.Host == "" {
			return nil, fmt.Errorf("invalid %s upstream URL %q", name, address)
		}
		g.upstreams[name] = &upstream{name: name, proxy: newReverseProxy(name, target, logger)}
	}
	return g, nil
}

func newReverseProxy(name string, target *url.URL, logger *slog.Logger) *httputil.ReverseProxy {
	transport := &http.Transport{
		Proxy:                 http.ProxyFromEnvironment,
		DialContext:           (&net.Dialer{Timeout: 3 * time.Second, KeepAlive: 30 * time.Second}).DialContext,
		MaxIdleConns:          100,
		MaxIdleConnsPerHost:   20,
		IdleConnTimeout:       90 * time.Second,
		ResponseHeaderTimeout: 20 * time.Second,
	}
	proxy := httputil.NewSingleHostReverseProxy(target)
	proxy.Transport = transport
	proxy.ErrorLog = log.New(io.Discard, "", 0)
	originalDirector := proxy.Director
	proxy.Director = func(req *http.Request) {
		originalDirector(req)
		req.Host = target.Host
	}
	proxy.ErrorHandler = func(w http.ResponseWriter, r *http.Request, err error) {
		logger.Error("upstream request failed", "upstream", name, "method", r.Method, "path", r.URL.Path, "error", err)
		httpx.WriteError(w, http.StatusBadGateway, "upstream_unavailable", "Сервис временно недоступен.")
	}
	return proxy
}

func (g *Gateway) Handler() http.Handler {
	root := http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		path := r.URL.Path
		if path == "/healthz" {
			httpx.WriteJSON(w, http.StatusOK, map[string]any{
				"status":  "ok",
				"service": "gateway",
				"time":    time.Now().UTC().Format(time.RFC3339),
			})
			return
		}
		if path == "/api" {
			httpx.WriteJSON(w, http.StatusOK, map[string]any{
				"service": "stayflow-api-gateway",
				"status":  "ok",
				"routes": map[string]string{
					"web_app":          "/",
					"auth":             "/api/auth/*",
					"cities":           "/api/cities?q=",
					"hotels_and_rooms": "/api/hotels/*, /api/rooms/*",
					"search":           "/api/search",
					"bookings":         "/api/bookings/*",
					"reports":          "/api/reports/*",
					"payments":         "/api/payments/*",
					"operator":         "/api/operator/*",
					"tickets":          "/api/tickets/*",
					"payment_webhook":  "/api/webhooks/payments",
				},
			})
			return
		}

		// Never expose service-to-service endpoints through the public gateway.
		if hasSegmentPrefix(path, "/internal") {
			httpx.WriteError(w, http.StatusNotFound, "not_found", "Маршрут не найден.")
			return
		}

		switch {
		case path == "/api/webhooks/payments":
			r.URL.Path = "/webhooks/payments"
			r.URL.RawPath = ""
			g.upstreams["payments"].proxy.ServeHTTP(w, r)
		case hasSegmentPrefix(path, "/api/auth"):
			g.upstreams["identity"].proxy.ServeHTTP(w, r)
		case hasSegmentPrefix(path, "/api/cities") || hasSegmentPrefix(path, "/api/hotels") || hasSegmentPrefix(path, "/api/rooms"):
			g.upstreams["catalog"].proxy.ServeHTTP(w, r)
		case hasSegmentPrefix(path, "/api/search") || hasSegmentPrefix(path, "/api/bookings") || hasSegmentPrefix(path, "/api/reports"):
			g.upstreams["bookings"].proxy.ServeHTTP(w, r)
		case hasSegmentPrefix(path, "/api/payments") || hasSegmentPrefix(path, "/api/operator"):
			g.upstreams["payments"].proxy.ServeHTTP(w, r)
		case hasSegmentPrefix(path, "/api/tickets"):
			g.upstreams["support"].proxy.ServeHTTP(w, r)
		case hasSegmentPrefix(path, "/api"):
			httpx.WriteError(w, http.StatusNotFound, "not_found", "Маршрут не найден.")
		default:
			// Built React SPA (index.html + hashed Vite assets) and SPA fallback.
			g.serveSPA(w, r)
		}
	})

	return httpx.Chain(root, httpx.RequestID(), httpx.AccessLog(g.logger), httpx.Recoverer(g.logger))
}

func hasSegmentPrefix(path, prefix string) bool {
	return path == prefix || strings.HasPrefix(path, prefix+"/")
}
