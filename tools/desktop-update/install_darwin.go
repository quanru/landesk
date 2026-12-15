package main

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"path/filepath"
	"time"
)

const mainBinary = "Contents/MacOS/LanDesk"
const helperBinary = "Contents/MacOS/landesk-update"

func unpack(bundle, next string) error {
	parent := filepath.Dir(next)
	if err := exec.Command("/usr/bin/ditto", "-xk", bundle, parent).Run(); err != nil {
		return err
	}
	app := filepath.Join(parent, "LanDesk.app")
	requirement := `anchor apple generic and identifier "dev.quanru.localdesk" and certificate leaf[subject.OU] = "62S977T8M3"`
	if err := exec.Command("/usr/bin/codesign", "--verify", "--strict", "--deep", "-R="+requirement, app).Run(); err != nil {
		return err
	}
	if err := exec.Command("/usr/sbin/spctl", "--assess", "--type", "execute", app).Run(); err != nil {
		return err
	}
	if err := os.Remove(next); err != nil {
		return err
	}
	return os.Rename(app, next)
}

func activate(root, work string, automatic bool) error {
	if filepath.Base(root) != "LanDesk.app" {
		return errors.New("expected LanDesk.app")
	}
	_, daemonErr := os.Stat("/Library/LaunchDaemons/md.lifeos.LanDesk_service.plist")
	service := daemonErr == nil && root == "/Applications/LanDesk.app"
	if service && automatic {
		fmt.Println("manual")
		return nil
	}
	next := filepath.Join(work, "next")
	old := filepath.Join(work, "previous.app")
	if err := os.Rename(root, old); err != nil {
		return err
	}
	restore := func(reason error) error {
		if err := os.Rename(old, root); err != nil {
			return fmt.Errorf("%w: restore %s: %v", reason, old, err)
		}
		return reason
	}
	if err := os.Rename(next, root); err != nil {
		return restore(err)
	}
	exited := false
	restart := func() error {
		if service {
			script := `do shell script "/bin/launchctl kickstart -k system/md.lifeos.LanDesk_service" with administrator privileges`
			if err := exec.Command("/usr/bin/osascript", "-e", script).Run(); err != nil {
				return err
			}
			if err := exec.Command("/bin/launchctl", "kickstart", "-k", fmt.Sprintf("gui/%d/md.lifeos.LanDesk_server", os.Getuid())).Run(); err != nil {
				return err
			}
		}
		requestExit()
		exited = true
		time.Sleep(time.Second)
		return launch(filepath.Join(root, mainBinary))
	}
	if err := restart(); err != nil {
		if moveErr := os.Rename(root, next); moveErr != nil {
			return errors.Join(err, moveErr)
		}
		reason := restore(err)
		if exited {
			return errors.Join(reason, launch(filepath.Join(root, mainBinary)))
		}
		return reason
	}
	return os.RemoveAll(old)
}

func managed(root, action, channel, tag string) (bool, error) { return false, nil }
