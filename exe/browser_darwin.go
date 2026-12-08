//go:build darwin

package main

import (
	"os"
	"os/exec"
	"path/filepath"
)

// macOS : fenêtre d'application Chrome, Edge ou Brave ; sinon navigateur par défaut (Safari).
func openWindow(url, profile string, wait bool) chan struct{} {
	done := make(chan struct{})
	home, _ := os.UserHomeDir()
	apps := []string{
		"Google Chrome.app/Contents/MacOS/Google Chrome",
		"Microsoft Edge.app/Contents/MacOS/Microsoft Edge",
		"Brave Browser.app/Contents/MacOS/Brave Browser",
		"Chromium.app/Contents/MacOS/Chromium",
	}
	for _, base := range []string{"/Applications", filepath.Join(home, "Applications")} {
		for _, a := range apps {
			p := filepath.Join(base, a)
			if _, err := os.Stat(p); err != nil {
				continue
			}
			cmd := exec.Command(p, browserArgs(url, profile)...)
			if cmd.Start() == nil {
				go func() { cmd.Wait(); close(done) }()
				return done
			}
		}
	}
	exec.Command("open", url).Start()
	return done // le serveur local reste actif tant que l'application tourne (Cmd+Q pour quitter)
}

func fatal(text string) {
	exec.Command("osascript", "-e", `display alert "OmniStay" message "`+text+`"`).Run()
	os.Exit(1)
}
