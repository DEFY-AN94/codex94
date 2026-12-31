#!/usr/bin/env python3
"""Exercise the real scanner in disposable Git repositories, never this history."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


SCANNER = Path(__file__).resolve().parents[1] / "security_check.sh"
# Assemble test data at runtime so these script sources contain no machine path
# or credential-shaped literal outside the scanner's existing test boundary.
TRUST_PATH = "/" + "Users/" + "synthetic/" + "runtime"
TOKEN = "gh" + "p_" + "A" * 36


class SecurityCheckFixtureTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="Codex94SecurityTests-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.environment = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        self.environment.update(GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)
        (self.root / "script").mkdir()
        shutil.copyfile(SCANNER, self.root / "script/security_check.sh")
        self.write("Codex94/Services/CodexAppServerClient.swift",
                   'let arguments = ["-s", "read-only", "-a", "never", "app-server", "--stdio"]\n')
        self.write("Codex94/Services/SnapshotCache.swift", "struct SnapshotCache {}\n")
        self.write("Codex94.xcodeproj/project.pbxproj",
                   "ENABLE_HARDENED_RUNTIME = YES;\nENABLE_APP_SANDBOX = NO;\n")
        self.write("Codex94Tests/Fixture.swift", "// Synthetic fixture.\n")
        self.git("init", "--quiet")
        self.git("config", "user.name", "Synthetic Fixture")
        self.git("config", "user.email", "test" + "@" + "example.com")
        self.git("config", "commit.gpgsign", "false")
        self.git("config", "core.hooksPath", str(self.root / "disabled-hooks"))
        self.commit()

    def git(self, *arguments):
        return subprocess.run(["git", *arguments], cwd=self.root, env=self.environment,
                              stdin=subprocess.DEVNULL, capture_output=True, text=True,
                              timeout=10, check=True)

    def write(self, relative, text):
        path = self.root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")

    def commit(self):
        self.git("add", "--all")
        self.git("commit", "--quiet", "-m", "Synthetic scanner fixture")

    def scan(self, expected_error=None, root=None, arguments=()):
        root = root or self.root
        shell = ["/bin/bash"]
        environment = self.environment.copy()
        if os.name == "nt":
            # Git for Windows also ships Bash as sh.exe in its minimal distribution.
            bin_dir = Path(shutil.which("git")).parents[1] / "usr/bin"
            bash = bin_dir / "bash.exe"
            shell = [str(bash if bash.is_file() else bin_dir / "sh.exe"), "-o", "igncr"]
            environment["PATH"] = str(bin_dir) + os.pathsep + environment["PATH"]
        result = subprocess.run([*shell, "./script/security_check.sh", *arguments],
                                cwd=root, env=environment, stdin=subprocess.DEVNULL,
                                capture_output=True, text=True, timeout=30)
        if expected_error is None:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("Static security check passed.", result.stdout)
        else:
            self.assertNotEqual(result.returncode, 0)
            self.assertIn(expected_error, result.stderr)
        return result

    def historical_only(self, relative, text):
        self.write(relative, text)
        self.commit()
        self.write(relative, "// Removed synthetic observation.\n")
        self.commit()

    def shallow_clone(self):
        # A root commit has no parent to cut off, so add one before cloning.
        self.write("Codex94Tests/Fixture.swift", "// Latest synthetic fixture.\n")
        self.commit()
        parent = tempfile.TemporaryDirectory(prefix="Codex94SecurityShallow-")
        self.addCleanup(parent.cleanup)
        clone = Path(parent.name) / "clone"
        self.git("clone", "--quiet", "--depth", "1", self.root.as_uri(), str(clone))
        self.assertEqual(self.git("-C", str(clone), "rev-parse", "--is-shallow-repository").stdout,
                         "true\n")
        return clone

    def test_exact_trust_path_and_private_alias_allowed_in_current_and_history_tests(self):
        self.scan()
        contents = TRUST_PATH + "\n/private" + TRUST_PATH + "\n"
        self.write("Codex94Tests/Fixture.swift", contents)
        self.scan()
        self.historical_only("Codex94Tests/Fixture.swift", contents)
        self.scan()

    def test_other_synthetic_paths_and_same_prefix_are_rejected_in_current_tests(self):
        for path in [TRUST_PATH + "/child", TRUST_PATH + "-other",
                     TRUST_PATH.removesuffix("runtime") + "elsewhere"]:
            with self.subTest(path=path):
                self.write("Codex94Tests/Fixture.swift", path + "\n")
                self.scan("unapproved identity fixture found in tests")

    def test_other_synthetic_path_is_rejected_in_history_tests(self):
        self.historical_only("Codex94Tests/Fixture.swift", TRUST_PATH + "/child\n")
        self.scan("unapproved identity fixture exists in Git history")

    def test_exact_path_remains_rejected_in_current_production(self):
        self.write("Codex94/Production.swift", TRUST_PATH + "\n")
        self.scan("machine path or email found outside approved fixtures")

    def test_exact_path_remains_rejected_in_production_history(self):
        self.historical_only("Codex94/Production.swift", TRUST_PATH + "\n")
        self.scan("machine path or email exists in Git history")

    def test_claude_state_file_may_be_named_only_by_the_usage_cache_reader(self):
        self.write("Codex94/Services/ClaudeLocalUsageCacheReader.swift",
                   'static let fileName = ".claude.json"\n')
        self.scan()
        self.write("Codex94/Stores/Elsewhere.swift", 'let path = ".claude.json"\n')
        self.scan("Claude state file referenced outside the usage-cache reader")

    def test_credential_store_and_oauth_patterns_remain_rejected_in_production(self):
        for text in ['let item = "Claude Code-credentials"\n',
                     'let path = ".credentials.json"\n',
                     'let status = SecItemAdd(query, nil)\n',
                     'let url = "https://api.anthropic.com/api/oauth/usage"\n']:
            with self.subTest(text=text):
                self.write("Codex94/Services/Reader.swift", text)
                self.scan("prohibited credential or direct-HTTP pattern found")
        self.write("Codex94/Services/Reader.swift", "// nothing\n")
        self.scan()

    def test_windows_has_no_network_or_account_access_exception(self):
        path = "windows/QuotaReader/AppServer.cs"
        self.write(path, '"account/rateLimits/read"\n')
        self.scan()
        for marker in ["HttpClient", "System.Net.Sockets", "account/read", "account/usage/read",
                       "CredRead", "ProtectedData", "auth" + ".json"]:
            with self.subTest(marker=marker):
                self.write(path, marker + "\n")
                self.scan("prohibited Windows data source")
        self.write(path, "// Reader\n")
        for path in ["windows/QuotaProbe/Program.cs", "windows/Tray/Program.cs", "windows/Tray/Panel.xaml"]:
            with self.subTest(path=path):
                self.write(path, "HttpClient\n")
                self.scan("prohibited Windows data source")
                self.write(path, "")

    def test_credentials_remain_rejected_in_current_tests(self):
        self.write("Codex94Tests/Fixture.swift", TOKEN + "\n")
        self.scan("possible committed credential or private key found")

    def test_credentials_remain_rejected_in_test_history(self):
        self.historical_only("Codex94Tests/Fixture.swift", TOKEN + "\n")
        self.scan("possible credential or private key exists in Git history")

    def test_shallow_clone_is_refused_instead_of_hiding_older_history(self):
        self.historical_only("Codex94Tests/Fixture.swift", TOKEN + "\n")
        clone = self.shallow_clone()
        self.scan("shallow Git clone", root=clone)
        self.git("-C", str(clone), "fetch", "--quiet", "--unshallow")
        self.scan("possible credential or private key exists in Git history", root=clone)

    def test_installer_flag_scans_only_the_fetched_commits_of_a_shallow_clone(self):
        note = "history scans cover only the fetched commits"
        self.assertNotIn(note, self.scan(arguments=["--allow-shallow-history"]).stdout)
        clone = self.shallow_clone()
        self.assertIn(note, self.scan(root=clone, arguments=["--allow-shallow-history"]).stdout)

    def test_unknown_argument_is_rejected(self):
        self.scan("unknown argument '--skip-history'", arguments=["--skip-history"])


if __name__ == "__main__":
    unittest.main()
