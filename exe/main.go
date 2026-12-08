// OmniStay pour Windows : petit serveur local + fenêtre d'application Microsoft Edge (ou Chrome).
// Les données restent sur l'ordinateur (profil dédié dans %LOCALAPPDATA%\OmniStay).
package main

import (
	_ "embed"
	"fmt"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

//go:embed app/index.html
var page []byte

const port = 47833 // port fixe : l'origine reste la même, donc les données sont conservées

func main() {
	url := fmt.Sprintf("http://127.0.0.1:%d/", port)
	ln, err := net.Listen("tcp", fmt.Sprintf("127.0.0.1:%d", port))
	if err != nil {
		// OmniStay est déjà ouvert : on ouvre simplement une nouvelle fenêtre
		if alreadyRunning(url) {
			openWindow(url, dataDir(), false)
			return
		}
		fatal("OmniStay ne peut pas démarrer : le port " + fmt.Sprint(port) + " est utilisé par un autre programme.")
		return
	}
	mux := http.NewServeMux()
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/__omnistay" {
			w.Write([]byte("ok"))
			return
		}
		if r.URL.Path != "/" && r.URL.Path != "/index.html" {
			http.NotFound(w, r)
			return
		}
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "no-store")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Write(page)
	})
	srv := &http.Server{Handler: mux, ReadHeaderTimeout: 10 * time.Second}
	go srv.Serve(ln)
	done := openWindow(url, dataDir(), true)
	<-done
}

func alreadyRunning(url string) bool {
	c := http.Client{Timeout: 2 * time.Second}
	r, err := c.Get(url + "__omnistay")
	if err != nil {
		return false
	}
	defer r.Body.Close()
	return r.StatusCode == 200
}

func dataDir() string {
	base := os.Getenv("LOCALAPPDATA")
	if base == "" {
		base, _ = os.UserConfigDir()
	}
	if base == "" {
		base = os.TempDir()
	}
	d := filepath.Join(base, "OmniStay", "navigateur")
	os.MkdirAll(d, 0o755)
	return d
}

func browserArgs(url, profile string) []string {
	return []string{
		"--app=" + url,
		"--user-data-dir=" + profile,
		"--no-first-run",
		"--no-default-browser-check",
		"--disable-features=Translate",
		"--window-size=1366,860",
	}
}

func contains(list []string, s string) bool {
	for _, x := range list {
		if strings.EqualFold(x, s) {
			return true
		}
	}
	return false
}
