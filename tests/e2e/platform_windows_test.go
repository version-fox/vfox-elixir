// Copyright 2026 vfox-elixir contributors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//   http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

//go:build windows

package e2e

import (
	"flag"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"syscall"
	"testing"
	"time"
	"unsafe"
)

// TestConsoleUninstall runs only in a child with a private console. A pipe
// must not authorize a skip even with a console attached.
func TestConsoleUninstall(t *testing.T) {
	if flag.NArg() != 4 {
		return
	}
	bin, target, key, lockPath := flag.Arg(0), flag.Arg(1), flag.Arg(2), flag.Arg(3)
	kernel := syscall.NewLazyDLL("kernel32.dll")
	var pid, count uint32
	if n, _, _ := kernel.NewProc("GetConsoleProcessList").Call(uintptr(unsafe.Pointer(&pid)), 1); n != 1 || int(pid) != os.Getpid() {
		t.Fatal("refusing to send input to a shared console")
	}
	screen, err := os.Open("CONOUT$")
	if err != nil {
		t.Fatal(err)
	}
	defer screen.Close()
	input, err := os.OpenFile("CONIN$", os.O_RDWR, 0)
	if err != nil {
		t.Fatal(err)
	}
	defer input.Close()
	os.Unsetenv("CI")
	os.Unsetenv("GITHUB_ACTIONS")
	t.Setenv("VFOX_ASK_SKIP_WINDOWS_CLEANUP", target)
	cmd := exec.CommandContext(t.Context(), bin, "uninstall", target)
	cmd.Stdout, cmd.Stderr = os.Stdout, os.Stderr
	if key == "pipe" {
		cmd.Stdin = strings.NewReader("S\r\n")
		if err := cmd.Run(); err == nil {
			t.Fatal("piped S confirmed the uninstall")
		}
		return
	}
	cmd.Stdin = input
	start := time.Now()
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	read := kernel.NewProc("ReadConsoleOutputCharacterW")
	var buf [4096]uint16
	for deadline := time.Now().Add(10 * time.Second); ; time.Sleep(50 * time.Millisecond) {
		ok, _, err := read.Call(screen.Fd(), uintptr(unsafe.Pointer(&buf[0])), uintptr(len(buf)), 0, uintptr(unsafe.Pointer(&count)))
		text := syscall.UTF16ToString(buf[:count])
		if ok == 0 || time.Now().After(deadline) {
			t.Fatalf("missing console prompt (%v): %s", err, strings.TrimSpace(text))
		}
		if strings.Contains(text, target) && strings.Contains(text, "[N,S]") {
			break
		}
	}
	// Win32 INPUT_RECORD containing a KEY_EVENT_RECORD for one key press.
	event := struct {
		kind, padding          uint16
		down                   uint32
		repeat, vk, scan, char uint16
		modifiers              uint32
	}{kind: 1, down: 1, repeat: 1, vk: uint16(strings.ToUpper(key)[0]), char: uint16(key[0])}
	if key != "s" {
		event.modifiers = 0x10 // SHIFT_PRESSED
	}
	write := kernel.NewProc("WriteConsoleInputW")
	if ok, _, err := write.Call(input.Fd(), uintptr(unsafe.Pointer(&event)), 1, uintptr(unsafe.Pointer(&count))); ok == 0 || count != 1 {
		t.Fatal(err)
	}
	// A missing prompt must fail the test even if vfox also reported cancellation.
	if err := cmd.Wait(); (err == nil) != (key == "S" && lockPath == "") {
		t.Fatalf("unexpected vfox exit: %v", err)
	}
	if key == "s" && time.Since(start) < 19*time.Second {
		t.Fatal("lowercase s must not answer the prompt")
	}
}

// TestWindowsProgramsHaveExtensions checks that the programs the steps run
// through vfox exec carry their extension. vfox 1.1.0 looks a command up in the
// PATH of the SDKs by the name as typed, without PATHEXT, so a bare name is not
// found on Windows.
func TestWindowsProgramsHaveExtensions(t *testing.T) {
	for _, program := range []string{erlProgram, elixirProgram} {
		if filepath.Ext(program) == "" {
			t.Errorf("%q has no extension, so vfox exec does not find it on Windows", program)
		}
	}
}

// TestFakeWindowsElixirScript checks the batch file of the fake installation.
// cmd needs CRLF line endings, so no bare LF may appear in it.
func TestFakeWindowsElixirScript(t *testing.T) {
	if !strings.HasPrefix(fakeWindowsElixir, "@echo off\r\n") {
		t.Errorf("fakeWindowsElixir does not start with @echo off: %q", fakeWindowsElixir)
	}
	if !strings.Contains(fakeWindowsElixir, fakeBanner) {
		t.Errorf("fakeWindowsElixir does not print the banner: %q", fakeWindowsElixir)
	}
	if strings.Count(fakeWindowsElixir, "\n") != strings.Count(fakeWindowsElixir, "\r\n") {
		t.Errorf("fakeWindowsElixir has a bare LF: %q", fakeWindowsElixir)
	}
}

// TestFakeInstallLayoutWindows checks the Scoop layout of the fake installation:
// the Detect hook names it after its VERSION file, 1.99.0.
func TestFakeInstallLayoutWindows(t *testing.T) {
	userHome := `C:\Users\user`
	fake := newFakeInstall(userHome, "26")

	wantRoot := filepath.Join(userHome, "scoop", "apps", "elixir", "1.99.0")
	if fake.root != wantRoot || fake.name != "1.99.0" {
		t.Errorf("newFakeInstall() root %q name %q, want root %q name %q",
			fake.root, fake.name, wantRoot, "1.99.0")
	}
	found := false
	for _, file := range fake.files {
		if file.path == "bin/elixir.bat" {
			found = true
		}
	}
	if !found {
		t.Error("the fake installation has no bin/elixir.bat")
	}
}

// TestOfficialVersionWindows checks the version name of an installer build, for
// a release candidate as well.
func TestOfficialVersionWindows(t *testing.T) {
	version := officialVersion("1.19.0-rc.2", "28")
	if version != "1.19.0-rc.2-elixir-otp-28" {
		t.Errorf("officialVersion = %q", version)
	}
	if _, ok := windowsInstallerURL(version); !ok {
		t.Errorf("windowsInstallerURL(%q) has no URL", version)
	}
}

// TestEnvKeysFoldWindows checks that variable names are case-insensitive on
// Windows, so that an override of Home replaces Home.
func TestEnvKeysFoldWindows(t *testing.T) {
	if envKeyFold("Path") != envKeyFold("PATH") {
		t.Fatal("envKeyFold does not fold case on Windows")
	}
	got := vfoxEnv([]string{"Home=/x", "PATH=/bin"}, map[string]string{"HOME": "/y"})
	if want := []string{"PATH=/bin", "HOME=/y"}; !slices.Equal(got, want) {
		t.Errorf("vfoxEnv() = %q, want %q", got, want)
	}
}

// TestQuoteWordWindows checks the words of a logged command line on Windows.
func TestQuoteWordWindows(t *testing.T) {
	tests := []struct {
		in, want string
	}{
		{"elixir@1.16.2-elixir-otp-26", "elixir@1.16.2-elixir-otp-26"},
		{"", `""`},
		{`C:\Program Files\x`, `"C:\Program Files\x"`},
		{`say "hi"`, `"say \"hi\""`},
	}
	for _, tt := range tests {
		if got := quoteWord(tt.in); got != tt.want {
			t.Errorf("quoteWord(%q) = %s, want %s", tt.in, got, tt.want)
		}
	}
}

// TestIsolatedEnvWindows checks that the Windows isolation points the profile
// and the local application data into the given user home.
func TestIsolatedEnvWindows(t *testing.T) {
	userHome := `C:\Users\user`
	env := isolatedEnv(userHome)
	if env["USERPROFILE"] != userHome {
		t.Errorf("USERPROFILE = %q, want %q", env["USERPROFILE"], userHome)
	}
	if want := filepath.Join(userHome, "AppData", "Local"); env["LOCALAPPDATA"] != want {
		t.Errorf("LOCALAPPDATA = %q, want %q", env["LOCALAPPDATA"], want)
	}
}

// TestHomeOnWindowsHasNoSpace checks that the default Windows home has no space
// in its path: the Erlang/OTP steps need one, see homeMayContainSpace. The space
// case is covered by installSpacedHome.
func TestHomeOnWindowsHasNoSpace(t *testing.T) {
	if homeMayContainSpace {
		t.Error("homeMayContainSpace is true on Windows")
	}
	if strings.Contains(homePattern, " ") {
		t.Errorf("homePattern %q has a space", homePattern)
	}
}
