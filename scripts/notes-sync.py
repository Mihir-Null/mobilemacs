"""One noninteractive sync. Emacs keeps saved paths and hashes until success."""
import hashlib
import json
import os
import subprocess
import sys
from pathlib import Path


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def git(*args):
    result = subprocess.run(["git", "--literal-pathspecs", *args], timeout=60,
                            stdin=subprocess.DEVNULL, capture_output=True)
    # Avoid including credential-bearing URLs from Git's diagnostics.
    if result.returncode and args[0] in ("fetch", "push"):
        print("Check network and Git credentials, then retry")
        sys.exit(3)
    require(not result.returncode, f"Git {args[0]} failed. Check repository in Termux")
    return result.stdout.decode().rstrip("\n")


def verify_files(queue):
    for name, digest in queue.items():
        path = Path(name)
        require(path.suffix == ".org" and not path.is_absolute()
                and ".." not in path.parts and path.is_file()
                and path.absolute() == path.resolve()
                and hashlib.sha256(path.read_bytes()).hexdigest() == digest,
                "Saved note moved or changed. Review and save again")


def sync(root, state, queue):
    for path in (root.absolute(), root.resolve()):
        require(not path.is_relative_to("/content") and not
                {"com.maneeshacooray.gitling", "com.maneeshacooray.gitling.documents"}
                .intersection(path.parts), "Use a local repository outside document providers")
    root = root.resolve()
    os.chdir(root)
    require(Path(git("rev-parse", "--show-toplevel")).resolve() == root,
            "Choose the root of a dedicated Notes repository")
    branch = git("symbolic-ref", "--quiet", "HEAD")
    remote = git("for-each-ref", "--format=%(upstream:remotename)", branch)
    target = git("for-each-ref", "--format=%(upstream:remoteref)", branch)
    require(remote and remote != "." and not remote.startswith("-")
            and target.startswith("refs/heads/"), "Configure an upstream branch first")
    url = git("remote", "get-url", remote)
    require(url == git("remote", "get-url", "--push", "--all", remote),
            "Specify one matching fetch and push destination")
    pin = hashlib.sha256(repr((branch, remote, target, url)).encode()).hexdigest()
    previous = json.loads(state.read_text()) if state.exists() else {}
    require(previous.get("pin", pin) == pin, "Branch or remote changed. Review repository")

    def remember(base=None, tip=None):
        tmp = state.with_suffix(".tmp")
        tmp.write_text(json.dumps(dict(pin=pin, base=base, tip=tip)))
        tmp.replace(state)

    if not previous:
        remember()
    git("fetch", "--no-tags", "--no-recurse-submodules", remote, target)
    upstream = git("rev-parse", "FETCH_HEAD")
    head = git("rev-parse", "HEAD")
    gitdir = Path(git("rev-parse", "--absolute-git-dir"))
    require(branch == git("symbolic-ref", "HEAD") and not any(
        (gitdir / f).exists() for f in ("MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD",
                                        "rebase-merge", "rebase-apply", "sequencer", "index.lock")),
        "Finish the active Git operation first")
    require(not git("diff", "--cached", "--name-only"), "Review staged changes first")
    behind, ahead = map(int, git("rev-list", "--left-right", "--count",
                                 f"{upstream}...{head}").split())
    require(not (behind and ahead), "Branches diverged. Reconcile in Termux")
    if ahead:
        require((previous.get("base"), previous.get("tip")) == (upstream, head),
                "Local commits need manual review")
    verify_files(queue)
    if behind:
        # An offline capture can coexist with an update to a different
        # page. Never stash, overwrite or commit other work on the phone.
        changes = git("status", "--porcelain", "-z", "--no-renames",
                      "--untracked-files=all").split("\0")
        require(all(entry[3:] in queue for entry in changes if entry),
                "Remote changes pending. Review local edits")
        incoming = git("diff", "--no-renames", "--name-only", "-z", head, upstream)
        require(queue.keys().isdisjoint(incoming.split("\0")),
                "Same note changed on both devices. Review in Termux")
        git("merge", "--ff-only", "--no-autostash", "--no-overwrite-ignore", upstream)
        head = upstream
        verify_files(queue)
    if queue:
        files = list(queue)
        git("add", "--intent-to-add", "--", *files)
        if git("diff", "--name-only", "--", *files):
            verify_files(queue)
            git("commit", "--only", "-m", "Update mobile Org notes", "--", *files)
            new = git("rev-parse", "HEAD")
            changed = git("diff", "--no-renames", "--name-only", "-z",
                          head, new).rstrip("\0").split("\0")
            require(git("rev-parse", "HEAD^") == head and set(changed) <= queue.keys()
                    and not git("diff", "--name-only", new, "--", *files),
                    "Unexpected changes in commit. Review locally")
            verify_files(queue)
            head = new
            remember(upstream, head)
    if head != upstream:
        git("push", "--no-force", "--no-follow-tags", "--recurse-submodules=no",
            remote, f"{head}:{target}")
    remember()


if __name__ == "__main__":
    for key in list(os.environ):
        if key.startswith("GIT_"):
            del os.environ[key]
    os.environ.update(GIT_TERMINAL_PROMPT="0", GH_PROMPT_DISABLED="1",
                      GIT_SSH_COMMAND="ssh -o BatchMode=yes -o StrictHostKeyChecking=yes")
    try:
        sync(Path(sys.argv[1]), Path(sys.argv[2]), dict(json.load(sys.stdin)))
        print("Synced")
    except subprocess.TimeoutExpired:
        print("Git timed out. Retry when online")
        sys.exit(3)
    except (OSError, ValueError):
        sys.exit("Check Notes folder, Git installation and sync state")
