package gateway

import (
	"bytes"
	"errors"
	"fmt"
	"io/fs"
	"mime"
	"net/http"
	"os"
	"path"
	"path/filepath"
	"strings"
	"time"

	"stayflow/internal/platform/httpx"
)

// openWebFS validates that WEB_DIR contains a built React application
// (index.html + assets/*) and returns a read-only filesystem rooted there.
func openWebFS(dir string) (fs.FS, error) {
	dir = strings.TrimSpace(dir)
	if dir == "" {
		return nil, errors.New("WEB_DIR is empty: build the frontend (npm run build) or set WEB_DIR")
	}
	abs, err := filepath.Abs(dir)
	if err != nil {
		return nil, fmt.Errorf("resolve WEB_DIR %q: %w", dir, err)
	}
	info, err := os.Stat(abs)
	if err != nil {
		return nil, fmt.Errorf("WEB_DIR %q is not available: %w", abs, err)
	}
	if !info.IsDir() {
		return nil, fmt.Errorf("WEB_DIR %q is not a directory", abs)
	}
	if _, err := os.Stat(filepath.Join(abs, "index.html")); err != nil {
		return nil, fmt.Errorf("WEB_DIR %q does not contain index.html: %w", abs, err)
	}
	return os.DirFS(abs), nil
}

// serveSPA serves a file from the built frontend when it exists. Unknown
// extension-less routes fall back to index.html so client-side routing works;
// missing asset-like paths return a JSON 404 instead of HTML.
func (g *Gateway) serveSPA(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet && r.Method != http.MethodHead {
		httpx.WriteError(w, http.StatusNotFound, "not_found", "Маршрут не найден.")
		return
	}
	clean := path.Clean("/" + r.URL.Path)
	rel := strings.TrimPrefix(clean, "/")
	if rel == "" || rel == "." {
		g.serveIndex(w, r)
		return
	}
	if strings.HasPrefix(rel, ".") || strings.Contains(rel, "/.") || strings.Contains(rel, "..") {
		httpx.WriteError(w, http.StatusNotFound, "not_found", "Файл не найден.")
		return
	}
	if data, err := fs.ReadFile(g.webFS, rel); err == nil {
		cache := "no-cache"
		if strings.HasPrefix(rel, "assets/") {
			cache = "public, max-age=31536000, immutable"
		}
		serveWebBytes(w, r, rel, webContentType(rel), cache, data)
		return
	}
	if strings.HasPrefix(rel, "assets/") || path.Ext(rel) != "" {
		httpx.WriteError(w, http.StatusNotFound, "not_found", "Файл не найден.")
		return
	}
	g.serveIndex(w, r)
}

func (g *Gateway) serveIndex(w http.ResponseWriter, r *http.Request) {
	data, err := fs.ReadFile(g.webFS, "index.html")
	if err != nil {
		if g.logger != nil {
			g.logger.Error("read SPA index.html failed", "error", err)
		}
		httpx.WriteError(w, http.StatusServiceUnavailable, "web_unavailable", "Веб-интерфейс временно недоступен.")
		return
	}
	serveWebBytes(w, r, "index.html", "text/html; charset=utf-8", "no-cache", data)
}

func serveWebBytes(w http.ResponseWriter, r *http.Request, name, contentType, cacheControl string, content []byte) {
	w.Header().Set("Content-Type", contentType)
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.Header().Set("Cache-Control", cacheControl)
	http.ServeContent(w, r, name, time.Time{}, bytes.NewReader(content))
}

func webContentType(name string) string {
	switch strings.ToLower(path.Ext(name)) {
	case ".html":
		return "text/html; charset=utf-8"
	case ".js", ".mjs":
		return "text/javascript; charset=utf-8"
	case ".css":
		return "text/css; charset=utf-8"
	case ".svg":
		return "image/svg+xml"
	case ".json", ".map":
		return "application/json; charset=utf-8"
	case ".woff2":
		return "font/woff2"
	case ".png":
		return "image/png"
	case ".jpg", ".jpeg":
		return "image/jpeg"
	case ".webp":
		return "image/webp"
	case ".ico":
		return "image/x-icon"
	}
	if ct := mime.TypeByExtension(path.Ext(name)); ct != "" {
		return ct
	}
	return "application/octet-stream"
}
