//go:build windows

package main

import (
	"os"
	"os/exec"
	"path/filepath"
	"syscall"
	"unsafe"
)

func candidates() []string {
	var out []string
	for _, env := range []string{"ProgramFiles(x86)", "ProgramFiles", "LOCALAPPDATA"} {
		b := os.Getenv(env)
		if b == "" {
			continue
		}
		out = append(out,
			filepath.Join(b, "Microsoft", "Edge", "Application", "msedge.exe"),
			filepath.Join(b, "Google", "Chrome", "Application", "chrome.exe"),
			filepath.Join(b, "BraveSoftware", "Brave-Browser", "Application", "brave.exe"),
		)
	}
	return out
}

// Ouvre la fenêtre d'application ; le canal se ferme quand l'utilisateur la ferme.
func openWindow(url, profile string, wait bool) chan struct{} {
	done := make(chan struct{})
	for _, p := range candidates() {
		if _, err := os.Stat(p); err != nil {
			continue
		}
		cmd := exec.Command(p, browserArgs(url, profile)...)
		if err := cmd.Start(); err != nil {
			continue
		}
		go func() { cmd.Wait(); close(done) }()
		return done
	}
	// Aucun navigateur compatible : navigateur par défaut, et le serveur reste actif
	exec.Command("rundll32", "url.dll,FileProtocolHandler", url).Start()
	message("OmniStay est ouvert dans votre navigateur.\n\nGardez cette fenêtre de message ouverte pendant l'utilisation : cliquez sur OK pour quitter OmniStay.\n\nConseil : installez Microsoft Edge ou Google Chrome pour une vraie fenêtre d'application.")
	close(done)
	return done
}

func message(text string) {
	u := syscall.NewLazyDLL("user32.dll").NewProc("MessageBoxW")
	t, _ := syscall.UTF16PtrFromString(text)
	c, _ := syscall.UTF16PtrFromString("OmniStay")
	u.Call(0, uintptr(unsafe.Pointer(t)), uintptr(unsafe.Pointer(c)), 0x40)
}

func fatal(text string) { message(text) }
