package main

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"time"
)

const mainBinary = "landesk"
const helperBinary = "landesk-update"

func unpack(bundle, next string) error {
	return exec.Command("/usr/bin/tar", "--no-same-owner", "--no-same-permissions", "-xzf", bundle, "-C", next).Run()
}

func systemInstall(root string) bool {
	if filepath.Dir(root) != "/opt" || !strings.HasPrefix(filepath.Base(root), "landesk") {
		return false
	}
	unit, err := os.ReadFile("/etc/systemd/system/landesk.service")
	return err == nil && strings.Contains("\n"+string(unit)+"\n", "\nExecStart="+root+"/landesk --service\n")
}
func managed(root, action, channel, tag string) (bool, error) {
	if !systemInstall(root) {
		if _, err := os.Stat("/etc/systemd/system/landesk.service"); err == nil || !os.IsNotExist(err) {
			fmt.Println("mismatch")
			return true, nil
		}
		if os.Geteuid() == 0 {
			return true, errors.New("unknown system installation")
		}
		return false, nil
	}
	if os.Geteuid() == 0 {
		return false, nil
	}
	if action == "automatic" {
		fmt.Println("manual")
		return true, nil
	}
	if !idle(filepath.Join(root, mainBinary)) {
		fmt.Println("busy")
		return true, nil
	}
	// The privileged copy fetches and verifies the release independently.
	cmd := exec.Command("/usr/bin/pkexec", filepath.Join(root, helperBinary), "install", channel, tag)
	output, err := cmd.Output()
	if err != nil {
		return true, err
	}
	if !strings.HasSuffix(string(output), "installed\n") {
		fmt.Println("busy")
		return true, nil
	}
	requestExit()
	time.Sleep(time.Second)
	return true, launch(filepath.Join(root, mainBinary))
}
func activate(root, work string, automatic bool) error {
	app := filepath.Join(root, mainBinary)
	if os.Geteuid() != 0 {
		requestExit()
		time.Sleep(time.Second)
		return replaceFiles(root, work, func() error { return launch(app) })
	}
	if !systemInstall(root) {
		return errors.New("system installation changed")
	}
	err := replaceFiles(root, work, func() error {
		if err := exec.Command("/usr/bin/systemctl", "restart", "landesk.service").Run(); err != nil {
			return err
		}
		time.Sleep(4 * time.Second)
		return exec.Command("/usr/bin/systemctl", "is-active", "--quiet", "landesk.service").Run()
	})
	if err == nil {
		fmt.Println("installed")
	}
	return err
}
