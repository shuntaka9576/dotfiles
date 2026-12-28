"""Run with python3 home-manager/programs/gh/test_agent.py. No GitHub or Keychain access."""

import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
BUILD = """
let
  d = (builtins.getFlake ("path:" + toString ./.)).darwinConfigurations.shuntaka;
in import ./home-manager/programs/gh/agent.nix {
  inherit (d) pkgs;
  aliases = d.config.home-manager.users.shuntaka.programs.zsh.shellAliases;
  security = "mock-security";
  gh = "mock-gh";
}
"""


def test_launchers():
    package = subprocess.check_output(
        ["nix", "build", "--no-link", "--print-out-paths", "--impure", "--expr", BUILD],
        cwd=ROOT,
        text=True,
    ).strip()
    with tempfile.TemporaryDirectory() as directory:
        root = Path(directory)
        env = dict(
            HOME=directory,
            PATH=f"{root}:{package}/bin:{os.environ['PATH']}",
            GIT_CONFIG_GLOBAL=str(root / "global"),
            GIT_CONFIG_NOSYSTEM="1",
            GIT_CONFIG_COUNT="1",
            GIT_CONFIG_KEY_0="test.keep",
            GIT_CONFIG_VALUE_0="yes",
            GIT_EXEC_PATH=directory,
            GIT_SSH_COMMAND="false",
            GH_TOKEN="parent",
            GITHUB_TOKEN="parent",
        )

        def script(name, body):
            path = root / name
            path.write_text("#!/bin/bash\nset -eu -o pipefail\n" + body)
            path.chmod(0o700)

        def run(*args, fail=False, stdin=None, **extra):
            result = subprocess.run(
                args,
                cwd=root,
                env=env | extra,
                input=stdin,
                capture_output=True,
                text=True,
            )
            assert "dummy-pat" not in result.stdout + result.stderr
            assert (result.returncode != 0) == fail, (args, result.stderr)
            return result.stdout.strip()

        (root / "global").write_text(
            "[init]\n defaultBranch = main\n"
            '[url "git@github.com:"]\n insteadOf = https://github.com/\n'
            '[credential]\n helper = !touch "$HOME/fallback"\n'
        )
        script(
            "mock-security",
            """
            echo "$*" >> "$HOME/calls"
            case ${KEYCHAIN:-ok} in
                missing) exit 1 ;;
                empty) exit 0 ;;
            esac
            [[ "$*" == "find-generic-password -a shuntaka9576 -s github-ai-development -w" ]]
            echo dummy-pat
            """,
        )
        script(
            "mock-gh",
            """
            [[ "$GH_TOKEN" == dummy-pat && -z "${GITHUB_TOKEN+x}" ]]
            if [[ $1 == api ]]; then echo "${LOGIN:-shuntaka9576}"; else echo "$*"; fi
            """,
        )
        for name in ["claude", "codex", "agy"]:
            script(
                name,
                """
                [[ -z "${GH_TOKEN+x}${GITHUB_TOKEN+x}" ]]
                [[ $(git config test.keep) == yes && "$GIT_CONFIG_COUNT" == 2 ]]
                if [[ ${1:-} == run ]]; then shift; exec "$@"; fi
                printf '%s\\n' "${0##*/}" "$@" | paste -sd '|' -
                """,
            )

        # Only the fake HTTPS transport touches the local bare repository.
        script(
            "git-remote-https",
            """
            [[ $2 == https://github.com/shuntaka9576/demo.git ]]
            printf 'url=%s\\n\\n' "$2" | git credential fill | grep -qx 'password=dummy-pat'
            if [[ ${REJECT:-} == yes ]]; then
                printf 'url=%s\\n\\n' "$2" | git credential reject
                exit 1
            fi
            exec git remote-ext "$1" "git %s $HOME/remote.git"
            """,
        )
        run("git", "init", "--bare", "-b", "main", "remote.git")
        for alias, expected in [
            ("c", "claude|--chrome|--dangerously-skip-permissions|--enable-auto-mode"),
            ("co", "codex"),
            ("a", "agy|--dangerously-skip-permissions"),
        ]:
            assert run("dev", alias, "two words") == expected + "|two words"
        for name in ["claude", "codex", "agy"]:
            assert run(name + "-dev", "resume") == name + "|resume"
        run("dev", "bad", fail=True)
        run("dev", "c", GIT_CONFIG_COUNT="invalid", fail=True)

        def agent(*args, **kwargs):
            return run("dev", "co", "run", *args, **kwargs)

        https = "https://github.com/shuntaka9576/demo.git"
        ssh = "git@github.com:shuntaka9576/demo.git"
        assert run("git", "ls-remote", "--get-url", https) == ssh
        for url in [https, ssh, "ssh://git@github.com/shuntaka9576/demo.git"]:
            assert agent("git", "ls-remote", "--get-url", url) == https
            assert run("dev", "git", "ls-remote", "--get-url", url) == https
        assert run("dev", "git", "config", "test.keep") == "yes"
        run("dev", "gh", "auth", "token", fail=True)
        agent("git", "ls-remote", "git@github.com:other/demo.git", fail=True)
        agent(
            "git",
            "credential",
            "fill",
            fail=True,
            stdin="url=https://github.com/shuntaka9576-other/demo.git\n\n",
        )
        agent("gh", "auth", "token", fail=True)
        assert not (root / "calls").exists()

        agent("git", "clone", ssh, "work")
        assert (
            agent("git", "-C", "work", "remote", "get-url", "--push", "origin") == https
        )
        assert run("git", "-C", "work", "config", "remote.origin.url") == ssh
        run(
            "git",
            "-C",
            "work",
            "-c",
            "user.name=test",
            "-c",
            "user.email=test@example.com",
            "commit",
            "--allow-empty",
            "-m",
            "test",
        )
        agent("git", "-C", "work", "push", "origin", "main")
        agent("git", "-C", "work", "pull", "--ff-only")
        assert len((root / "calls").read_text().splitlines()) == 3
        run("dev", "git", "-C", "work", "push", "--dry-run", "origin", "main")
        assert len((root / "calls").read_text().splitlines()) == 4
        for action in ["list", "create", "diff", "view"]:
            assert agent("gh", "pr", action) == "pr " + action
            assert run("dev", "gh", "pr", action) == "pr " + action
        run("ai-github-setup", "--check")
        run("ai-github-setup", "--check", LOGIN="wrong-owner", fail=True)
        agent("git", "ls-remote", ssh, REJECT="yes", fail=True)
        for state in ["missing", "empty"]:
            run("dev", "gh", "pr", "list", KEYCHAIN=state, fail=True)
            run("dev", "git", "ls-remote", ssh, KEYCHAIN=state, fail=True)
            agent("gh", "pr", "list", KEYCHAIN=state, fail=True)
            agent("git", "ls-remote", ssh, KEYCHAIN=state, fail=True)
        assert not (root / "fallback").exists()
        assert run("git", "ls-remote", "--get-url", https) == ssh


if __name__ == "__main__":
    test_launchers()
    print("GitHub agent tests passed")
