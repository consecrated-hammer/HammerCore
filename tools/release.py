#!/usr/bin/env python3
"""Release an addon: check it, tag it, wait for GitHub, check what was published.

Usage: release.py <addon> --version X.Y.Z              check only, changes nothing
       release.py <addon> --version X.Y.Z --publish    then tag, push and verify
       release.py <addon> --version X.Y.Z --verify     check a release already out

--publish releases to CurseForge, GitHub and usually Discord, so only use it
once Kevin has asked for the release. The release commit must already be on
main, pushed and through Lint.

If --publish stops after pushing the tag, don't tag again: fix the cause and
use --verify.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
sys.path.insert(0, str(TOOLS))
import release_check  # noqa: E402
import toc_check  # noqa: E402

POLL = 10
WAIT = 1200
NOT_SHIPPED = {"tests", "tools", "docs", ".github"}


class ReleaseError(RuntimeError):
    pass


def run(*command: str, cwd: Path | None = None) -> str:
    result = subprocess.run(command, cwd=cwd, capture_output=True, text=True, timeout=180)
    if result.returncode:
        raise ReleaseError(f"{' '.join(command[:3])}: {(result.stderr or result.stdout).strip()[-400:]}")
    return result.stdout.strip()


def repository(addon: Path) -> str:
    found = re.search(r"github\.com[:/](.+?)(?:\.git)?$", run("git", "remote", "get-url", "origin", cwd=addon))
    if not found:
        raise ReleaseError("origin isn't a GitHub repository")
    return found.group(1)


def ready_to_tag(addon: Path, tag: str) -> str:
    """The commit to tag: clean, on main, pushed and not tagged yet."""
    run("git", "fetch", "--quiet", "origin", "main", cwd=addon)
    if run("git", "status", "--porcelain", cwd=addon):
        raise ReleaseError("uncommitted files; commit or stash them first")
    head = run("git", "rev-parse", "HEAD", cwd=addon)
    if run("git", "rev-parse", "--abbrev-ref", "HEAD", cwd=addon) != "main":
        raise ReleaseError("not on main")
    if head != run("git", "rev-parse", "origin/main", cwd=addon):
        raise ReleaseError("main isn't level with origin/main")
    # Both spellings start a release, so either one means this version is taken.
    names = {tag, release_check.plain(tag)}
    taken = names & set(run("git", "tag", "--list", cwd=addon).split())
    remote = run("git", "ls-remote", "--tags", "origin", cwd=addon)
    taken |= {name for name in names if re.search(rf"refs/tags/{re.escape(name)}(\^{{}})?$", remote, re.MULTILINE)}
    if taken:
        raise ReleaseError(f"{taken.pop()} already exists; use --verify to check that release")
    return head


def will_announce(repo: str, version: str) -> bool:
    """release.yml posts to Discord unless it's a pre-release or this variable is off."""
    variables = json.loads(run("gh", "variable", "list", "-R", repo, "--json", "name,value"))
    return "-" not in version and not any(v["name"] == "ANNOUNCE_RELEASES" and v["value"] == "off" for v in variables)


def find_run(repo: str, workflow: str, commit: str, branch: str) -> dict | None:
    runs = json.loads(run("gh", "run", "list", "-R", repo, "--workflow", workflow, "--commit", commit, "--limit", "20",
                          "--json", "databaseId,headBranch,status,conclusion,url"))
    return next((r for r in runs if r["headBranch"] == branch), None)


def wait_for_run(repo: str, workflow: str, commit: str, branch: str) -> dict:
    deadline = time.monotonic() + WAIT
    missing_until = time.monotonic() + 120
    while True:
        found = find_run(repo, workflow, commit, branch)
        if found and found["status"] == "completed":
            if found["conclusion"] != "success":
                raise ReleaseError(f"{workflow} finished as {found['conclusion']}: {found['url']}")
            return found
        if not found and time.monotonic() > missing_until:
            raise ReleaseError(f"no {workflow} run for {branch} at {commit[:7]}")
        if time.monotonic() > deadline:
            raise ReleaseError(f"{workflow} is still running after {WAIT // 60} minutes: {found['url']}")
        time.sleep(POLL)


def check_zip(archive: Path, name: str, version: str) -> list[str]:
    """What's wrong with a packaged zip."""
    problems = []
    with tempfile.TemporaryDirectory() as temp, zipfile.ZipFile(archive) as package:
        names = package.namelist()
        if any(Path(n).is_absolute() or ".." in Path(n).parts for n in names):
            return ["the zip has unsafe paths"]
        package.extractall(temp)
        folder = Path(temp) / name
        tocs = release_check.toc_versions(folder) if folder.is_dir() else {}
        if not tocs:
            return [f"the zip has no {name} folder with a TOC"]
        for toc, (found, _) in tocs.items():
            if found != version:
                problems.append(f"{toc} in the zip says {found}, not {version}")
            try:
                loaded = toc_check.toc_loaded(folder, folder / toc)
            except SystemExit as exc:
                problems.append(f"{toc}: {exc}")
                continue
            problems += [f"{toc} loads {lua}, which isn't in the zip" for lua in sorted(loaded)
                         if not (folder / lua).is_file()]
        shipped = {Path(n).parts[1] for n in names if len(Path(n).parts) > 2} & NOT_SHIPPED
        problems += [f"the zip ships {folder}/" for folder in sorted(shipped)]
    return problems


def check_published(addon: Path, repo: str, tag: str, version: str) -> list[str]:
    problems = []
    release = json.loads(run("gh", "release", "view", tag, "-R", repo, "--json", "isDraft,isPrerelease,assets"))
    if release["isDraft"]:
        problems.append("the GitHub release is a draft")
    if release["isPrerelease"] != ("-" in version):
        problems.append("the GitHub release has the wrong pre-release setting")
    zips = [a["name"] for a in release["assets"] if a["name"].endswith(".zip")]
    if len(zips) != 1:
        problems.append(f"expected one zip on the GitHub release, found {zips or 'none'}")
    with tempfile.TemporaryDirectory() as temp:
        for name in zips:
            run("gh", "release", "download", tag, "-R", repo, "--pattern", name, "--dir", temp)
            problems += check_zip(Path(temp) / name, addon.name, version)
    commit = run("gh", "api", f"repos/{repo}/commits/{tag}", "--jq", ".sha")
    found = find_run(repo, "release.yml", commit, tag)
    if not found:
        return problems + [f"no Release run found for {tag}"]
    if found["conclusion"] != "success":
        problems.append(f"the Release run is {found['conclusion'] or found['status']}: {found['url']}")
    log = run("gh", "run", "view", str(found["databaseId"]), "-R", repo, "--log")
    # The packager only uploads there with a key and project ID, and passes without.
    if not re.search(r"Uploading \S+\.zip \(.*\) to https://\S*curseforge\.com/projects/\d+\n.*Success!", log):
        problems.append("the Release log doesn't show a CurseForge upload")
    print("Discord announcement: " + ("posted" if re.search(r"Z announced ", log) else "not posted"))
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("addon", help="addon name under /mnt/docker/apps/wow-addons, or a path")
    parser.add_argument("--version", required=True, help="with or without v")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--publish", action="store_true", help="tag and push, which releases it to players")
    mode.add_argument("--verify", action="store_true", help="only check a release that's already out")
    args = parser.parse_args(argv)
    addon = release_check.resolve(args.addon)
    version = release_check.plain(args.version)
    tag = f"v{version}"
    pushed = False
    try:
        repo = repository(addon)
        if not args.verify:
            commit = ready_to_tag(addon, tag)
            if release_check.main([str(addon), "--version", version]):
                return 1
            print("Waiting for Lint on main", flush=True)
            wait_for_run(repo, "lint.yml", commit, "main")
            print("Discord: " + ("will announce it" if will_announce(repo, version) else "no announcement"))
            if not args.publish:
                print(f"{addon.name} {version} is ready. Nothing was tagged; --publish releases it.")
                return 0
            run("git", "tag", "-a", tag, commit, "-m", f"{addon.name} {version}", cwd=addon)
            run("git", "push", "--quiet", "origin", f"refs/tags/{tag}", cwd=addon)
            pushed = True
            print(f"Pushed {tag}. Waiting for the release build", flush=True)
            wait_for_run(repo, "release.yml", commit, tag)
        problems = check_published(addon, repo, tag, version)
    except (ReleaseError, subprocess.TimeoutExpired) as exc:
        print(f"FAIL {exc}")
        if pushed:
            print(f"{tag} is already pushed. Don't tag again; use --verify once it's fixed.")
        return 1
    for problem in problems:
        print(f"FAIL {problem}")
    if not problems:
        print(f"PASS {addon.name} {version} is on GitHub and CurseForge accepted the upload.")
    return 1 if problems else 0


if __name__ == "__main__":
    raise SystemExit(main())
