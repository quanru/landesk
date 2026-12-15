package main

import (
	"crypto/ed25519"
	"crypto/sha256"
	"crypto/x509"
	_ "embed"
	"encoding/hex"
	"encoding/json"
	"encoding/pem"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"strconv"
	"strings"
	"time"
)

//go:embed public.pem
var publicPEM []byte

var buildNumber string // set by build.sh
const repo = "github.com/quanru/landesk"
const maxPackage = 512 << 20

var tagPattern = regexp.MustCompile(`^v([0-9]+\.[0-9]+\.[0-9]+)(-preview\.[0-9]+)?$`)
var namePattern = regexp.MustCompile(`^landesk-[a-zA-Z0-9._-]+$`)
var suffixes = map[string]string{
	"linux/amd64":   "-linux-x86_64.tar.gz",
	"darwin/amd64":  "-macos-intel.zip",
	"darwin/arm64":  "-macos-arm64.zip",
	"windows/amd64": "-windows-x86_64-unsigned.zip",
}
var client = &http.Client{Timeout: 10 * time.Minute, CheckRedirect: func(req *http.Request, via []*http.Request) error {
	if len(via) > 6 || req.URL.Scheme != "https" {
		return errors.New("invalid redirect")
	}
	return nil
}}

type artifact struct {
	Name   string
	Bytes  int64
	SHA256 string
}
type release struct {
	Tag     string   `json:"tag"`
	Version string   `json:"version"`
	Build   int      `json:"build"`
	Notes   string   `json:"notes"`
	Package artifact `json:"-"`
}
type envelope struct{ Manifest, Signature []byte }

func verify(data []byte, tag, channel, suffix string, current int, key ed25519.PublicKey) (release, error) {
	var invalid = errors.New("untrusted update")
	match := tagPattern.FindStringSubmatch(tag)
	if match == nil || (channel != "stable" && channel != "preview") || (channel == "preview") != (match[2] != "") || suffix == "" {
		return release{}, invalid
	}
	var signed envelope
	if json.Unmarshal(data, &signed) != nil || !ed25519.Verify(key, append([]byte("LanDesk/v1\n"+tag+"\n"), signed.Manifest...), signed.Signature) {
		return release{}, invalid
	}
	var m struct {
		Version, Notes string
		Build          int
		Packages       []artifact
	}
	if json.Unmarshal(signed.Manifest, &m) != nil || m.Version != match[1] || m.Build <= 0 {
		return release{}, invalid
	}
	var found artifact
	for _, p := range m.Packages {
		if !strings.HasSuffix(p.Name, suffix) {
			continue
		}
		hash, err := hex.DecodeString(p.SHA256)
		if found.Name != "" || err != nil || len(hash) != 32 || p.Bytes < 1 || p.Bytes > maxPackage || !namePattern.MatchString(p.Name) || !strings.HasPrefix(p.Name, fmt.Sprintf("landesk-%s-%d-", m.Version, m.Build)) {
			return release{}, invalid
		}
		found = p
	}
	if found.Name == "" {
		return release{}, invalid
	}
	if m.Build <= current {
		return release{}, nil
	}
	return release{tag, m.Version, m.Build, m.Notes, found}, nil
}
func fetch(url string, limit int64) ([]byte, error) {
	resp, err := client.Get(url)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	b, err := io.ReadAll(io.LimitReader(resp.Body, limit+1))
	if err != nil || int64(len(b)) > limit {
		return nil, errors.New("invalid feed size")
	}
	return b, nil
}
func assetURL(tag, name string) string {
	return "https://" + repo + "/releases/download/" + tag + "/" + name
}
func latest(channel string) (release, error) {
	current, err := strconv.Atoi(buildNumber)
	if err != nil || current < 1 {
		return release{}, errors.New("missing build number")
	}
	block, _ := pem.Decode(publicPEM)
	if block == nil {
		return release{}, errors.New("missing key")
	}
	key, err := x509.ParsePKIXPublicKey(block.Bytes)
	if err != nil {
		return release{}, err
	}
	pub, ok := key.(ed25519.PublicKey)
	if !ok {
		return release{}, errors.New("invalid key")
	}
	suffix := suffixes[runtime.GOOS+"/"+runtime.GOARCH]
	if suffix == "" {
		return release{}, errors.New("unsupported platform")
	}
	data, err := fetch("https://api.github.com/repos/quanru/landesk/releases?per_page=30", 4<<20)
	if err != nil {
		return release{}, err
	}
	var entries []struct {
		Tag               string `json:"tag_name"`
		Draft, Prerelease bool
		Assets            []struct{ Name string }
	}
	if err = json.Unmarshal(data, &entries); err != nil {
		return release{}, err
	}
	for _, e := range entries {
		if e.Draft || e.Prerelease != (channel == "preview") || !tagPattern.MatchString(e.Tag) {
			continue
		}
		var hasPackage, hasFeed bool
		for _, a := range e.Assets {
			hasPackage = hasPackage || strings.HasSuffix(a.Name, suffix)
			hasFeed = hasFeed || a.Name == "landesk-update.json"
		}
		if !hasPackage || !hasFeed {
			continue
		}
		raw, err := fetch(assetURL(e.Tag, "landesk-update.json"), 1<<20)
		if err != nil {
			return release{}, err
		}
		return verify(raw, e.Tag, channel, suffix, current, pub)
	}
	return release{}, nil
}
func copyVerified(dst io.Writer, src io.Reader, p artifact) error {
	h := sha256.New()
	n, err := io.Copy(io.MultiWriter(h, dst), io.LimitReader(src, p.Bytes+1))
	if err != nil {
		return err
	}
	if n != p.Bytes || hex.EncodeToString(h.Sum(nil)) != p.SHA256 {
		return errors.New("package checksum mismatch")
	}
	return nil
}

type progress struct{ total, written, last int64 }

func (p *progress) Write(b []byte) (int, error) {
	p.written += int64(len(b))
	if pct := p.written * 100 / p.total; pct > p.last {
		fmt.Println(pct)
		p.last = pct
	}
	return len(b), nil
}
func download(r release) (string, error) {
	cache, err := os.UserCacheDir()
	if err != nil {
		return "", err
	}
	dir := filepath.Join(cache, "LanDesk", "updates")
	if err = os.MkdirAll(dir, 0700); err != nil {
		return "", err
	}
	target := filepath.Join(dir, r.Package.Name)
	if f, err := os.Open(target); err == nil {
		err = copyVerified(io.Discard, f, r.Package)
		f.Close()
		if err == nil {
			return target, nil
		}
		if err = os.Remove(target); err != nil {
			return "", err
		}
	}
	resp, err := client.Get(assetURL(r.Tag, r.Package.Name))
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return "", fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	f, err := os.CreateTemp(dir, ".download-")
	if err != nil {
		return "", err
	}
	defer os.Remove(f.Name())
	err = copyVerified(io.MultiWriter(f, &progress{total: r.Package.Bytes}), resp.Body, r.Package)
	closeErr := f.Close()
	if err != nil {
		return "", err
	}
	if closeErr != nil {
		return "", closeErr
	}
	return target, os.Rename(f.Name(), target)
}
