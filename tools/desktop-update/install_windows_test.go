package main

import (
	"archive/zip"
	"os"
	"os/exec"
	"path/filepath"
	"testing"
	"time"
)

func TestWindowsArchive(t *testing.T) {
	for _, name := range []string{"data\\file", "../outside", "C:\\outside", "..\\outside"} {
		dir := t.TempDir()
		path := filepath.Join(dir, "asset.zip")
		f, err := os.Create(path)
		if err != nil {
			t.Fatal(err)
		}
		w := zip.NewWriter(f)
		if _, err = w.Create(name); err != nil {
			t.Fatal(err)
		}
		if err = w.Close(); err != nil {
			t.Fatal(err)
		}
		f.Close()
		if (unpack(path, dir) == nil) != (name == "data\\file") {
			t.Fatal(name)
		}
	}
}

func TestWindowsRunningHelper(t *testing.T) {
	if os.Getenv("LANDESK_TEST_CHILD") == "1" {
		time.Sleep(10 * time.Second)
		return
	}
	dir := t.TempDir()
	self, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	b, err := os.ReadFile(self)
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(dir, helperBinary)
	if err = os.WriteFile(path, b, 0700); err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command(path, "-test.run=TestWindowsRunningHelper")
	cmd.Env = append(os.Environ(), "LANDESK_TEST_CHILD=1")
	if err = cmd.Start(); err != nil {
		t.Fatal(err)
	}
	defer func() { cmd.Process.Kill(); cmd.Wait() }()
	work := t.TempDir()
	next := filepath.Join(work, "next")
	if err = os.Mkdir(next, 0700); err != nil {
		t.Fatal(err)
	}
	if err = os.WriteFile(filepath.Join(next, helperBinary), b, 0700); err != nil {
		t.Fatal(err)
	}
	if err = replaceFiles(dir, work, func() error { return nil }); err != nil {
		t.Fatal(err)
	}
	if _, err = os.Stat(path); err != nil {
		t.Fatal(err)
	}
}
