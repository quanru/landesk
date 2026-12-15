package main

import (
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestSignedUpdate(t *testing.T) {
	pub, priv, err := ed25519.GenerateKey(nil)
	if err != nil {
		t.Fatal(err)
	}
	const tag = "v1.5.2-preview.20261216"
	suffix := suffixes["windows/amd64"]
	pkg := artifact{"landesk-1.5.2-110-abcdef" + suffix, 3, fmt.Sprintf("%x", sha256.Sum256([]byte("abc")))}
	raw, _ := json.Marshal(map[string]any{"version": "1.5.2", "build": 110, "packages": []artifact{pkg}})
	sig := ed25519.Sign(priv, append([]byte("LanDesk/v1\n"+tag+"\n"), raw...))
	data, _ := json.Marshal(envelope{raw, sig})
	r, err := verify(data, tag, "preview", suffix, 109, pub)
	if err != nil || r.Package != pkg {
		t.Fatal(r, err)
	}
	for _, n := range []int{110, 111} {
		if r, err := verify(data, tag, "preview", suffix, n, pub); err != nil || r.Tag != "" {
			t.Fatal("offered older build")
		}
	}
	sig[0] ^= 1
	bad, _ := json.Marshal(envelope{raw, sig})
	for _, c := range []struct {
		data                 []byte
		tag, channel, suffix string
	}{
		{bad, tag, "preview", suffix}, {data, tag + "1", "preview", suffix}, {data, tag, "stable", suffix}, {data, tag, "preview", suffixes["linux/amd64"]},
	} {
		if _, err := verify(c.data, c.tag, c.channel, c.suffix, 109, pub); err == nil {
			t.Fatal("accepted invalid release")
		}
	}
	for _, s := range []string{"abc", "abcd", "ab", "abd"} {
		if (copyVerified(io.Discard, strings.NewReader(s), pkg) == nil) != (s == "abc") {
			t.Fatal(s)
		}
	}
}

func TestRollback(t *testing.T) {
	root := t.TempDir()
	work := t.TempDir()
	next := filepath.Join(work, "next")
	if err := os.Mkdir(next, 0700); err != nil {
		t.Fatal(err)
	}
	for path, text := range map[string]string{filepath.Join(root, "app"): "old", filepath.Join(root, "personal"): "keep", filepath.Join(next, "app"): "new", filepath.Join(next, "added"): "extra"} {
		if err := os.WriteFile(path, []byte(text), 0600); err != nil {
			t.Fatal(err)
		}
	}
	read := func(name string) string {
		b, err := os.ReadFile(filepath.Join(root, name))
		if err != nil {
			t.Fatal(err)
		}
		return string(b)
	}
	failure := errors.New("launch failed")
	if err := replaceFiles(root, work, func() error {
		if read("app") == "new" {
			return failure
		}
		return nil
	}); !errors.Is(err, failure) {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(root, "added")); !os.IsNotExist(err) || read("app") != "old" || read("personal") != "keep" {
		t.Fatal("failed rollback")
	}
	if err := replaceFiles(root, work, func() error { return nil }); err != nil || read("app") != "new" || read("personal") != "keep" {
		t.Fatal("failed replacement", err)
	}
}
