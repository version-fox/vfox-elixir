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
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"testing"
)

// erlProgram is the command that runs erl from an installed Erlang/OTP: the
// erl.exe in its bin directory. The extension is part of the name, see
// elixirProgram.
const erlProgram = "erl.exe"

// elixirProgram is the command that runs Elixir from an installed version: the
// bin\elixir.bat launcher. The extension is part of the name because vfox 1.1.0
// looks a command up in the PATH that EnvKeys sets by the name as typed, and it
// does not try the extensions of PATHEXT there. A bare "elixir" or "erl" is not
// found, and vfox exec then fails with "executable file not found in %PATH%".
const elixirProgram = "elixir.bat"

// homePattern is the name pattern of the VFOX_HOME that a Windows run creates
// when E2E_VFOX_HOME is unset. The path has no space, see homeMayContainSpace.
const homePattern = "vfox-home-"

// homeMayContainSpace is false on Windows too. The Erlang/OTP and Elixir steps
// run erl.exe and elixir.bat through vfox exec, and no step runs them from a
// path with a space. installSpacedHome checks the space case of the official
// installer on its own.
const homeMayContainSpace = false

// fakeWindowsElixir is bin\elixir.bat of a fake installation. Batch files need
// CRLF line endings, and the banner is printed for any arguments.
const fakeWindowsElixir = "@echo off\r\necho " + fakeBanner + "\r\n"

// officialVersion returns the vfox version name of an official Windows
// installer, such as 1.16.2-elixir-otp-26.
func officialVersion(elixir, otp string) string {
	return windowsVersionName(elixir, otp)
}

// isolatedEnv returns the variables that keep vfox and the Detect hook away from
// the real user's profile. The Detect hook reads %USERPROFILE%, %LOCALAPPDATA%
// and %ProgramFiles%; the last one is only read, never written.
func isolatedEnv(userHome string) map[string]string {
	return map[string]string{
		"USERPROFILE":   userHome,
		"HOME":          userHome,
		"LOCALAPPDATA":  filepath.Join(userHome, "AppData", "Local"),
		"APPDATA":       filepath.Join(userHome, "AppData", "Roaming"),
		"MISE_DATA_DIR": filepath.Join(userHome, "AppData", "Local", "mise"),
	}
}

// envKeyFold normalizes a variable name for comparison. Windows names are
// case-insensitive.
func envKeyFold(key string) string {
	return strings.ToUpper(key)
}

// quoteWord quotes one word of a command line for the log, in the Windows
// command-line style: a word with a space, a tab or a double quote is wrapped in
// double quotes, and the double quotes inside it are escaped.
func quoteWord(word string) string {
	if word != "" && !strings.ContainsAny(word, " \t\"") {
		return word
	}
	return `"` + strings.ReplaceAll(word, `"`, `\"`) + `"`
}

// newFakeInstall describes a fake Elixir installation in the Scoop layout under
// userHome. The Detect hook names a Scoop installation after its VERSION file.
func newFakeInstall(userHome, otp string) fakeInstall {
	name := fakeElixirVersion
	return fakeInstall{
		root: filepath.Join(userHome, "scoop", "apps", "elixir", name),
		name: name,
		files: []fakeFile{
			fakeVersionFile(),
			{path: "bin/elixir.bat", content: fakeWindowsElixir, mode: 0o755},
		},
	}
}

// Both Windows installs must verify the downloaded file before launching it.
func checkInstaller(t *testing.T, output, installer string) {
	t.Helper()

	if !strings.Contains(output, installer) {
		t.Fatalf("the install output does not name the installer %s\n--- output ---\n%s", installer, output)
	}
	verified := strings.Index(output, "Verified installer SHA-256: ")
	if verified < 0 || strings.Index(output, "install cmd: ") < verified {
		t.Fatalf("expected SHA-256 verification before the installer ran\n--- output ---\n%s", output)
	}
}

// installOfficialElixir installs an official Elixir build and runs hello.ex.
func (s *suite) installOfficialElixir(t *testing.T) {
	t.Helper()

	version := officialVersion(s.elixirVersion, s.otp)
	installer, ok := windowsInstallerURL(version)
	if !ok {
		t.Fatalf("%q is not a Windows version name", version)
	}
	spec := "elixir@" + version
	result := s.downloadVfox(t, nil, "install", "-y", spec)
	checkInstaller(t, result.output(), installer)
	s.runHello(t, spec)
}

// installHexMirror checks that hex.pm builds are refused on Windows: there are
// none, so the install must fail, and the message must say why.
func (s *suite) installHexMirror(t *testing.T) {
	t.Helper()

	spec := "elixir@" + hexVersionName(s.elixirVersion, s.otp)
	result := s.runVfox(t, "", map[string]string{"VFOX_ELIXIR_MIRROR": "hex"}, "install", "-y", spec)
	if result.err == nil {
		t.Fatalf("%s must fail on Windows, where hex.pm has no builds\n--- output ---\n%s",
			spec, result.output())
	}
	if !strings.Contains(result.output(), "Windows") {
		t.Fatalf("the failure should say that hex.pm builds are not available on Windows\n--- output ---\n%s",
			result.output())
	}
}

// checkHexSearch runs vfox search elixir hex, which must fail on Windows, where
// hex.pm has no builds, and say so.
func (s *suite) checkHexSearch(t *testing.T) {
	t.Helper()

	result := s.runVfox(t, "", nil, "search", "elixir", "hex")
	if result.err == nil {
		t.Fatalf("vfox search elixir hex must fail on Windows, where hex.pm has no builds\n--- output ---\n%s",
			result.output())
	}
	if !strings.Contains(result.output(), "not available on Windows") {
		t.Fatalf("the failure should say that the hex.pm builds are not available on Windows\n--- output ---\n%s",
			result.output())
	}
}

// installSpacedHome checks the installer and uninstaller with spaces and
// parentheses in both paths. No Erlang/OTP is needed for the registry checks.
func (s *suite) installSpacedHome(t *testing.T) {
	t.Helper()

	version := officialVersion(s.elixirVersion, s.otp)
	installer, ok := windowsInstallerURL(version)
	if !ok {
		t.Fatalf("%q is not a Windows version name", version)
	}
	home := tempDir(t, "tools (x86)-")
	if !strings.Contains(home, " (x86)") {
		t.Fatalf("missing space and parentheses in temporary home %q", home)
	}
	// Reproduce the Windows client policy in the child processes only.
	extra := map[string]string{"VFOX_HOME": home, "PSExecutionPolicyPreference": "Restricted"}
	s.downloadVfox(t, extra, "add", "--source", s.pluginZip, "elixir")
	other := "1.19.5-elixir-otp-28"
	if version == other {
		other = "1.16.2-elixir-otp-26"
	}
	otherSDK := filepath.Join(home, "cache", "elixir", "v-"+other, "elixir-"+other)
	s.downloadVfox(t, extra, "install", "-y", "elixir@"+other)
	checkRegistration(t, otherSDK, otherSDK)

	result := s.downloadVfox(t, extra, "install", "-y", "elixir@"+version)
	checkInstaller(t, result.output(), installer)
	sdk := filepath.Join(home, "cache", "elixir", "v-"+version, "elixir-"+version)
	checkRegistration(t, sdk, sdk)

	// The older install no longer owns the shared keys. Deny reads but allow
	// deletion: a failed open must not silently authorize removing its files.
	t.Run("unreadable uninstaller", func(t *testing.T) {
		path, err := syscall.UTF16PtrFromString(filepath.Join(otherSDK, "Uninstall.exe"))
		if err != nil {
			t.Fatal(err)
		}
		lock, err := syscall.CreateFile(path, syscall.GENERIC_READ, syscall.FILE_SHARE_DELETE, nil, syscall.OPEN_EXISTING, 0, 0)
		if err != nil {
			t.Fatal(err)
		}
		defer syscall.CloseHandle(lock)
		result := s.runVfox(t, "", extra, "uninstall", "elixir@"+other)
		if result.err == nil || !strings.Contains(result.output(), "Could not clean up") || !pathExists(filepath.Join(otherSDK, "bin", "elixir.bat")) {
			t.Fatalf("expected cleanup to stop before removing the SDK: %v\n%s", result.err, result.output())
		}
		checkRegistration(t, sdk, sdk)
	})

	// Give each attempt its own console. Hold the uninstaller itself open:
	// vfox 1.1.0 removes individual files before removing the directory.
	ask := func(key, lockPath string) {
		t.Helper()
		if lockPath != "" {
			lock, err := os.Open(lockPath)
			if err != nil {
				t.Fatal(err)
			}
			defer lock.Close()
		}
		cmd := exec.CommandContext(t.Context(), os.Args[0], "-test.run=^TestConsoleUninstall$", "--",
			s.vfox, "elixir@"+version, key, lockPath)
		cmd.Dir, cmd.Env = s.work, vfoxEnv(os.Environ(), s.environment(extra))
		cmd.SysProcAttr = &syscall.SysProcAttr{CreationFlags: 0x10, HideWindow: true} // CREATE_NEW_CONSOLE
		out, err := cmd.CombinedOutput()
		t.Logf("console %s: %s", key, out)
		want := "was not confirmed"
		if key == "S" {
			want = "Skipping Windows installer cleanup for elixir@" + version
		}
		if err != nil || !strings.Contains(string(out), want) {
			t.Fatalf("unexpected uninstall result for %q with lock %q: %v", key, lockPath, err)
		}
		checkRegistration(t, sdk, sdk)
	}
	help := s.mustVfox(t, "", extra, "uninstall", "--help")
	if strings.Contains(help.output(), "--skip-installer-cleanup") {
		s.mustVfox(t, "", extra, "uninstall", "--skip-installer-cleanup", "elixir@"+version)
		checkRegistration(t, sdk, sdk)
	} else {
		ask("pipe", "")
		ask("N", "")
		ask("s", "") // Invalid key: let choice time out.
		ask("S", filepath.Join(sdk, "Uninstall.exe"))
		ask("S", "")
	}
	if pathExists(filepath.Dir(sdk)) || !pathExists(filepath.Join(otherSDK, "bin", "elixir.bat")) {
		t.Fatal("skipping cleanup must remove only the requested installation")
	}
	// Reinstall so the ordinary uninstall below cleans the records left behind.
	s.downloadVfox(t, extra, "install", "-y", "elixir@"+version)
	s.mustVfox(t, "", extra, "uninstall", "elixir@"+other)
	checkRegistration(t, sdk, sdk)
	for _, file := range []string{"VERSION", filepath.Join("bin", "elixir.bat")} {
		if !pathExists(filepath.Join(sdk, file)) {
			t.Fatalf("the installer wrote no %s under %s\n--- output ---\n%s",
				file, sdk, result.output())
		}
	}
	s.mustVfox(t, "", extra, "uninstall", "elixir@"+version)
	checkRegistration(t, "", "")

	// Split the two keys between real installations. Running NSIS for either
	// would remove both keys, even the one that belongs to the other version.
	s.downloadVfox(t, extra, "install", "-y", "elixir@"+other)
	s.downloadVfox(t, extra, "install", "-y", "elixir@"+version)
	checkRegistration(t, sdk, sdk)
	cmd := exec.CommandContext(t.Context(), "reg.exe", "add", installKey, "/v", "InstallRoot",
		"/t", "REG_SZ", "/d", otherSDK, "/f", "/reg:32")
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("split the test registrations: %v\n%s", err, out)
	}
	checkRegistration(t, sdk, otherSDK)
	s.mustVfox(t, "", extra, "uninstall", "elixir@"+version)
	checkRegistration(t, "", otherSDK)
	s.mustVfox(t, "", extra, "uninstall", "elixir@"+other)
	checkRegistration(t, "", "")
}

const installKey = `HKLM\Software\Elixir\Elixir`

// An empty path means the corresponding entry should not exist.
func checkRegistration(t *testing.T, uninstall, root string) {
	t.Helper()
	for _, entry := range []struct{ key, value, sdk string }{
		{`HKLM\Software\Microsoft\Windows\CurrentVersion\Uninstall\Elixir`, "UninstallString", uninstall},
		{installKey, "InstallRoot", root},
	} {
		out, err := exec.CommandContext(t.Context(), "reg.exe", "query", entry.key, "/v", entry.value, "/reg:32").CombinedOutput()
		if entry.sdk == "" {
			if err == nil {
				t.Errorf("%s still registered after uninstall:\n%s", entry.key, out)
			}
		} else if err != nil || !strings.Contains(strings.ToLower(string(out)), strings.ToLower(entry.sdk)) {
			t.Fatalf("%s does not point to %s: %v\n%s", entry.key, entry.sdk, err, out)
		}
	}
}
