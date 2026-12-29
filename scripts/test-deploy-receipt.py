"""Exercise the real CI deploy step with disposable local command doubles.

No SSH, Docker service, database, or checkout is changed. The fake SSH runs
the exact remote command locally, including its stdin handling.
"""
from pathlib import Path
import os
import subprocess
import tempfile
import textwrap

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github/workflows/ci.yml"
REQUESTED = "a" * 40
NEWER = "b" * 40
OLDER = "c" * 40


def get_step():
    lines = WORKFLOW.read_text().splitlines()
    start = lines.index("      - name: Deploy the tested commit and verify readiness")
    run = lines.index("        run: |", start) + 1
    end = next(i for i in range(run, len(lines)) if lines[i].startswith("      - name:"))
    return textwrap.dedent("\n".join(lines[run:end])) + "\n"


SSH = r"""
case "$CASE" in
  truncated) exit 0 ;;
  pair_only) echo "Verified requested commit $DEPLOY_SHA is present in running image $CURRENT_SHA"; exit 0 ;;
  wrong_pair) echo "Verified requested commit $DEPLOY_SHA is present in running image $CURRENT_SHA"; echo "Verified the running image was built from $OLD_SHA"; exit 0 ;;
esac
for last do :; done
exec bash -c "$last"
"""

GIT = r"""
case "$1" in
  fetch) exit 0 ;;
  rev-parse) if [ -f "$DEPLOY_PATH/reset" ]; then echo "$DEPLOY_SHA"; else echo "$CURRENT_SHA"; fi ;;
  merge-base)
    if [ "$4" = origin/main ]; then
      if [ "$CASE" = unmerged_checkout ] && [ "$3" = "$CURRENT_SHA" ]; then exit 1; fi
      exit 0
    fi
    case "$CASE" in
      normal|recreate_*) [ "$3" = "$OLD_SHA" ] && [ "$4" = "$DEPLOY_SHA" ] ;;
      *) [ "$3" = "$DEPLOY_SHA" ] && [ "$4" = "$CURRENT_SHA" ] ;;
    esac ;;
  reset) echo reset >> "$MUTATIONS"; touch "$DEPLOY_PATH/reset" ;;
  *) exit 97 ;;
esac
"""

DOCKER = r"""
case "$*" in
  "compose ps -q caddy") if [ "$CASE" != missing_proxy ]; then echo proxy; fi ;;
  "inspect -f {{.State.Status}} proxy")
    if [ "$CASE" = restarting ] || { [ "$CASE" = recreate_proxy_bad ] && [ -f "$DEPLOY_PATH/recreated" ]; }; then
      echo restarting
    else
      echo running
    fi ;;
  "compose exec -T caddy sha256sum /etc/caddy/Caddyfile"|"compose exec -T caddy sha256sum /srv/ads.txt")
    # Mimic a process that consumes its stdin. The runner must not be streaming
    # the rest of the executing remote script through this file descriptor.
    cat >/dev/null
    case "$CASE" in
      stale|recreate_stale) echo "wrong file" ;;
      recreate_ok|recreate_proxy_bad) if [ -f "$DEPLOY_PATH/recreated" ]; then echo "same file"; else echo "wrong file"; fi ;;
      checksum_error) exit 1 ;;
      empty_checksum) exit 0 ;;
      *) echo "same file" ;;
    esac ;;
  "compose exec -T app printenv SOURCE_COMMIT")
    case "$CASE" in
      wrong_stamp) echo "$OLD_SHA" ;;
      normal|recreate_*) echo "$DEPLOY_SHA" ;;
      *) echo "$CURRENT_SHA" ;;
    esac ;;
  "compose exec -T app node -e "*) if [ "$CASE" = health_error ]; then exit 1; else echo "Verified internal app health: ok"; fi ;;
  "compose up -d --force-recreate caddy") echo "$*" >> "$MUTATIONS"; touch "$DEPLOY_PATH/recreated" ;;
  "compose build "*|"compose run "*|"compose pull "*|"compose up "*) echo "$*" >> "$MUTATIONS" ;;
  "compose ps --all"|"compose logs "*) exit 0 ;;
  *) echo "unexpected docker: $*" >&2; exit 96 ;;
esac
"""

CHECKSUM = r"""
if [ "$CASE" = missing_host ] && [ "$1" = Caddyfile ]; then exit 1; fi
echo "same file"
"""


def run_case(name, current, succeeds, mutates=False):
    with tempfile.TemporaryDirectory(prefix="deploy-receipt-") as tmp:
        temp = Path(tmp)
        bin_dir = temp / "bin"
        bin_dir.mkdir()
        for name_, body in {
            "ssh": SSH, "git": GIT, "docker": DOCKER,
            "sha256sum": CHECKSUM, "sleep": "exit 0",
        }.items():
            script = bin_dir / name_
            script.write_text("#!/bin/sh\n" + body)
            script.chmod(0o700)
        mutations = temp / "mutations"
        env = dict(os.environ, PATH=f"{bin_dir}:{os.environ['PATH']}",
                   DEPLOY_PATH=tmp, DEPLOY_SHA=REQUESTED, CURRENT_SHA=current,
                   OLD_SHA=OLDER, DEPLOY_KEY="dummy", KNOWN_HOSTS="dummy",
                   VPS_HOST="unused.invalid", VPS_USER="dummy", MUTATIONS=str(mutations),
                   CASE=name)
        result = subprocess.run(["bash", "-e", "-c", get_step()], env=env, cwd=tmp,
                                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                timeout=15)
        assert (result.returncode == 0) == succeeds, (name, result.stdout)
        assert mutations.exists() == mutates, (name, result.stdout)
        if succeeds:
            expected = REQUESTED if mutates else current
            assert f"Verified the running image was built from {expected}" in result.stdout
            assert "Verified internal app health: ok" in result.stdout
            if expected != REQUESTED:
                assert f"Verified requested commit {REQUESTED} is present in running image {expected}" in result.stdout
        elif name not in ("pair_only", "wrong_pair"):
            assert "Verified the running image was built from" not in result.stdout
        print(f"PASS {name}")


if __name__ == "__main__":
    run_case("same", REQUESTED, True)
    run_case("newer", NEWER, True)
    for failure in ("restarting", "missing_proxy", "stale", "checksum_error",
                    "empty_checksum", "missing_host", "health_error", "wrong_stamp",
                    "truncated", "pair_only", "wrong_pair", "unmerged_checkout"):
        run_case(failure, NEWER, False)
    run_case("normal", OLDER, True, mutates=True)
    run_case("recreate_ok", OLDER, True, mutates=True)
    run_case("recreate_proxy_bad", OLDER, False, mutates=True)
    run_case("recreate_stale", OLDER, False, mutates=True)
