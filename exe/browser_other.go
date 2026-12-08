//go:build !windows && !darwin

package main

import (
	"fmt"
	"os"
	"os/exec"
)

func openWindow(url, profile string, wait bool) chan struct{} {
	done := make(chan struct{})
	for _, p := range []string{"microsoft-edge", "google-chrome", "chromium", "chromium-browser"} {
		if path, err := exec.LookPath(p); err == nil {
			cmd := exec.Command(path, browserArgs(url, profile)...)
			if cmd.Start() == nil {
				go func() { cmd.Wait(); close(done) }()
				return done
			}
		}
	}
	fmt.Println("OmniStay est disponible sur", url, "(Ctrl+C pour quitter)")
	if os.Getenv("OMNISTAY_NO_BROWSER") == "" {
		exec.Command("xdg-open", url).Start()
	}
	return done // reste ouvert jusqu'à Ctrl+C
}

func fatal(text string) { fmt.Fprintln(os.Stderr, text); os.Exit(1) }
