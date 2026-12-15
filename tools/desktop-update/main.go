package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"time"
)

func main() {
	if err := run(os.Args[1:]); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
func run(args []string) error {
	if runtime.GOOS == "windows" {
		if self, err := os.Executable(); err == nil && filepath.Base(self) == helperBinary {
			previous := filepath.Join(filepath.Dir(self), ".landesk-update.previous.exe")
			if info, err := os.Lstat(previous); err == nil && info.Mode().IsRegular() {
				if err = os.Remove(previous); err != nil {
					fmt.Fprintln(os.Stderr, err)
				}
			}
		}
	}
	if len(args) == 1 && args[0] == "version" {
		fmt.Println(buildNumber)
		return nil
	}
	if len(args) < 2 || (args[1] != "stable" && args[1] != "preview") {
		return errors.New("missing update channel")
	}
	action, channel := args[0], args[1]
	r, err := latest(channel)
	if err != nil {
		return err
	}
	if action == "check" {
		return json.NewEncoder(os.Stdout).Encode(r)
	}
	if len(args) != 3 || r.Tag == "" || r.Tag != args[2] {
		return errors.New("release changed; check again")
	}
	self, err := os.Executable()
	if err != nil {
		return err
	}
	root := filepath.Dir(self)
	if runtime.GOOS == "darwin" {
		root = filepath.Dir(filepath.Dir(root))
	}
	if action == "install" || action == "automatic" {
		if handled, err := managed(root, action, channel, r.Tag); handled {
			return err
		}
	}
	archive, err := download(r)
	if err != nil || action == "download" {
		return err
	}
	if action != "install" && action != "automatic" {
		return errors.New("unknown operation")
	}
	return install(root, r, archive, action == "automatic")
}
func idle(app string) bool {
	ctx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
	defer cancel()
	err := exec.CommandContext(ctx, app, "--landesk-update-idle").Run()
	// Only an explicit acknowledgement counts. Existing launchers can exit 0 without starting the core.
	var status *exec.ExitError
	return errors.As(err, &status) && status.ExitCode() == 42
}
func stage(parent string, r release, archive string) (string, error) {
	work, err := os.MkdirTemp(parent, ".landesk-stage-")
	if err != nil {
		return "", err
	}
	ok := false
	defer func() {
		if !ok {
			os.RemoveAll(work)
		}
	}()
	src, err := os.Open(archive)
	if err != nil {
		return "", err
	}
	defer src.Close()
	bundle := filepath.Join(work, "package")
	f, err := os.OpenFile(bundle, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
	if err != nil {
		return "", err
	}
	err = copyVerified(f, src, r.Package)
	closeErr := f.Close()
	if err != nil {
		return "", err
	}
	if closeErr != nil {
		return "", closeErr
	}
	next := filepath.Join(work, "next")
	if err = os.Mkdir(next, 0755); err != nil {
		return "", err
	}
	if err = unpack(bundle, next); err != nil {
		return "", err
	}
	for _, name := range []string{mainBinary, helperBinary} {
		fi, err := os.Lstat(filepath.Join(next, name))
		if err != nil || !fi.Mode().IsRegular() {
			return "", errors.New("incomplete application")
		}
	}
	ok = true
	return work, nil
}

func install(root string, r release, archive string, automatic bool) error {
	app := filepath.Join(root, mainBinary)
	if !idle(app) {
		fmt.Println("busy")
		return nil
	}
	lock := filepath.Join(filepath.Dir(root), "."+filepath.Base(root)+".update-lock")
	if err := os.Mkdir(lock, 0700); err != nil {
		return err
	}
	defer os.Remove(lock)
	work, err := stage(filepath.Dir(root), r, archive)
	if err != nil {
		return err
	}
	defer func() {
		if _, err := os.Stat(filepath.Join(work, "previous.app")); os.IsNotExist(err) {
			os.RemoveAll(work)
		}
	}()
	if !idle(app) {
		fmt.Println("busy")
		return nil
	}
	if err = activate(root, work, automatic); err != nil {
		return err
	}
	return nil
}

func requestExit() {
	fmt.Println("restart")
	// Wait for the UI to drop its end of the pipe before replacing locked files.
	io.Copy(io.Discard, os.Stdin)
}

func launch(app string) error {
	cmd := exec.Command(app)
	cmd.Dir = filepath.Dir(app)
	if err := cmd.Start(); err != nil {
		return err
	}
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	select {
	case <-done:
		return errors.New("application exited at startup")
	case <-time.After(6 * time.Second):
		return nil
	}
}
