package main

import (
	"archive/zip"
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const mainBinary = "landesk.exe"
const helperBinary = "landesk-update.exe"

func unpack(bundle, next string) error {
	z, err := zip.OpenReader(bundle)
	if err != nil {
		return err
	}
	defer z.Close()
	root, err := os.OpenRoot(next)
	if err != nil {
		return err
	}
	defer root.Close()
	for _, entry := range z.File {
		name := filepath.FromSlash(strings.ReplaceAll(entry.Name, "\\", "/"))
		if !filepath.IsLocal(name) {
			return errors.New("invalid zip path")
		}
		if entry.FileInfo().IsDir() {
			continue
		}
		if !entry.Mode().IsRegular() {
			return errors.New("invalid zip entry")
		}
		if err = root.MkdirAll(filepath.Dir(name), 0755); err != nil {
			return err
		}
		src, err := entry.Open()
		if err != nil {
			return err
		}
		dst, err := root.OpenFile(name, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0755)
		if err != nil {
			src.Close()
			return err
		}
		_, err = io.Copy(dst, src)
		src.Close()
		if closeErr := dst.Close(); err != nil || closeErr != nil {
			return errors.Join(err, closeErr)
		}
	}
	return nil
}

func activate(root, work string, automatic bool) error {
	app := filepath.Join(root, mainBinary)
	requestExit()
	time.Sleep(time.Second)
	return replaceFiles(root, work, func() error { return launch(app) })
}

func managed(root, action, channel, tag string) (bool, error) { return false, nil }
