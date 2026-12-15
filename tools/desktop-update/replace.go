package main

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"runtime"
)

// Portable archives can be unpacked alongside unrelated files. Replace only
// package entries and retain the previous files until the launch succeeds.
func replaceFiles(root, work string, start func() error) error {
	next := filepath.Join(work, "next")
	entries, err := os.ReadDir(next)
	if err != nil {
		return err
	}
	old, err := os.MkdirTemp(filepath.Dir(root), ".landesk-backup-")
	if err != nil {
		return err
	}
	var moved, installed []string
	rollback := func(reason error) error {
		var undo error
		for _, name := range installed {
			undo = errors.Join(undo, os.Rename(filepath.Join(root, name), filepath.Join(next, name)))
		}
		for _, name := range moved {
			undo = errors.Join(undo, os.Rename(filepath.Join(old, name), filepath.Join(root, name)))
		}
		if undo != nil {
			return fmt.Errorf("%w; recovery files in %s: %v", reason, old, undo)
		}
		return errors.Join(reason, start(), os.Remove(old))
	}
	for _, entry := range entries {
		name := entry.Name()
		dst := filepath.Join(root, name)
		if _, err = os.Lstat(dst); err == nil {
			if err = os.Rename(dst, filepath.Join(old, name)); err != nil {
				return rollback(err)
			}
			moved = append(moved, name)
		} else if !os.IsNotExist(err) {
			return rollback(err)
		}
		if err = os.Rename(filepath.Join(next, name), dst); err != nil {
			return rollback(err)
		}
		installed = append(installed, name)
	}
	if err = start(); err != nil {
		return rollback(err)
	}
	if runtime.GOOS == "windows" {
		// The running image can be renamed but cannot be deleted until exit.
		running := filepath.Join(old, helperBinary)
		if _, err := os.Stat(running); err == nil {
			if err = os.Rename(running, filepath.Join(root, ".landesk-update.previous.exe")); err != nil {
				return err
			}
		}
	}
	return os.RemoveAll(old)
}
