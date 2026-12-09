"""Calculate release versions and publish Boogie's Guild Suite for WoW Forever."""

import argparse
import os
from pathlib import Path
import re
import subprocess
import tempfile
from zipfile import BadZipFile

from scripts.package_release import build_archive, validate_archive
from scripts.publish_release import METADATA, GitHub, GitHubRelease, read_json, write_json


TITLE = re.compile(
    r"(feat|fix|chore|ci|docs|style|refactor|perf|test|build|revert)"
    r"(?:\([^()\r\n]+\))?(!)?: \S[^\r\n]*"
)
GITHUB_MERGE_SUBJECT = re.compile(r"Merge pull request #[1-9][0-9]* from \S+/\S+")
TAG = re.compile(r"v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")
# A beta or alpha of the next version, such as v0.23.0-beta.2. CurseForge files a tag containing
# "beta" or "alpha" as that type, and any other tag as a release.
PRERELEASE = re.compile(TAG.pattern + r"-(alpha|beta)\.([1-9][0-9]*)")
CHANNELS = ("release", "beta", "alpha")
LEVELS = ("patch", "minor", "major")
LEGACY_RELEASE = "v0.4.4"
# What's New window's notes: each entry starts `{ id = N, version = "x.y.z",` on its own line.
NOTES = "BoogiesGuildSuite/WhatsNewNotes.lua"
NOTE = re.compile(r'^\s*\{ id = ([1-9][0-9]*), version = "([0-9]+\.[0-9]+\.[0-9]+)",', re.MULTILINE)
RELEASE_DIRECTORY = Path(".release").resolve()


def release_level(title, body=""):
    match = TITLE.fullmatch(title)
    if (match and match[2]) or re.search(r"^BREAKING[ -]CHANGE: \S", body, re.MULTILINE):
        return "major"
    return "minor" if match and match[1] == "feat" else "patch"


def bump(tag, level):
    version = list(map(int, TAG.fullmatch(tag).groups()))
    index = 2 - LEVELS.index(level)
    version[index] += 1
    version[index + 1:] = [0] * (2 - index)
    return "v" + ".".join(map(str, version))


def git(*args):
    return subprocess.check_output(["git", *args], text=True, encoding="utf-8").strip()


def channel_of(tag):
    if TAG.fullmatch(tag):
        return "release"
    match = PRERELEASE.fullmatch(tag)
    return match[4] if match else None


def release_tags():
    return [tag for tag in git("tag", "--list", "--sort=-version:refname").splitlines() if channel_of(tag)]


def stable_tags():
    return [tag for tag in release_tags() if TAG.fullmatch(tag)]


def release_source(tag):
    source = git("rev-parse", f"refs/tags/{tag}^{{commit}}")
    if source not in git("rev-list", "--first-parent", "HEAD").splitlines():
        raise ValueError(f"{tag} is outside HEAD's first-parent history")
    return source


def next_tag(tags, channel="release"):
    """The tag for HEAD on a channel: the next version from the latest release and the commits
    since, with -beta.N or -alpha.N counting that version's earlier betas or alphas."""
    if not tags:
        raise ValueError("Expected an existing stable tag to seed versioning")
    existing = [
        tag for tag in git("tag", "--points-at", "HEAD").splitlines() if channel_of(tag) == channel
    ]
    if len(existing) > 1:
        raise ValueError(f"Multiple {channel} tags point to HEAD")
    if existing:
        return existing[0]

    latest = tags[0]
    release_source(latest)
    levels = []
    for sha in git("rev-list", "--first-parent", f"{latest}..HEAD").splitlines():
        parents, subject, body = git("show", "-s", "--format=%P%x00%s%x00%b", sha).split("\0", 2)
        parent_count = len(parents.split())
        if parent_count == 2 and GITHUB_MERGE_SUBJECT.fullmatch(subject):
            # GitHub puts the PR title on the first line of the default merge body.
            subject = body.lstrip().partition("\n")[0]
        levels.append(release_level(subject, body))
    if not levels:
        raise ValueError(f"Nothing to publish: no commits since {latest}")
    version = bump(latest, max(levels, key=LEVELS.index))
    if channel == "release":
        return version
    earlier = [
        int(match[5]) for match in map(PRERELEASE.fullmatch, release_tags())
        if match and match[4] == channel and match[0].startswith(f"{version}-")
    ]
    return f"{version}-{channel}.{max(earlier, default=0) + 1}"


def notes_in(text):
    """{id: version} of the What's New entries in WhatsNewNotes.lua's text."""
    notes = {}
    for match in NOTE.finditer(text or ""):
        if match[1] in notes:
            raise ValueError(f"{NOTES} uses id {match[1]} twice")
        notes[match[1]] = match[2]
    return notes


def notes_problem(tag, head, base):
    """Why the notes at HEAD (text) do not suit `tag`, given those of the last release, or None.
    A feature release (x.y.0) needs entries of its own version; a fix release adds none."""
    version = ".".join((PRERELEASE.fullmatch(tag) or TAG.fullmatch(tag)).groups()[:3])
    old = notes_in(base)
    added = {id: v for id, v in notes_in(head).items() if id not in old}
    wrong = sorted(id for id, v in added.items() if v != version)
    if wrong:
        return (f"{NOTES}: entries {', '.join(wrong)} are not marked {version}, the version {tag} releases. "
                "Mark them with the version they ship in")
    if version.endswith(".0") and not added:
        return (f"{tag} brings new features, but {NOTES} has no entries for {version}: "
                "add what players will notice, for the What's New window")
    return None


def check_notes(channel):
    """Refuses to release a tag whose What's New notes are missing or marked for another version."""
    tags = stable_tags()
    try:
        tag = next_tag(tags, channel)
    except ValueError:
        return  # prepare() says what is wrong
    def show(ref):
        shown = subprocess.run(["git", "show", f"{ref}:{NOTES}"], capture_output=True, text=True, encoding="utf-8")
        return shown.stdout if shown.returncode == 0 else ""
    problem = notes_problem(tag, show("HEAD"), show(tags[0]) if tags else "")
    if problem:
        raise ValueError(problem)


def build_at_tag(tag, directory):
    with tempfile.TemporaryDirectory(prefix="boogies-guild-suite-release-") as temp:
        checkout = Path(temp) / "source"
        # BigWigs recognizes a standalone .git directory in the packaging checkout.
        git("clone", "--quiet", "--no-checkout", ".", str(checkout))
        git("-C", str(checkout), "remote", "set-url", "origin", git("remote", "get-url", "origin"))
        git("-C", str(checkout), "checkout", "--quiet", "--detach", f"refs/tags/{tag}")
        # BigWigs names the ZIP after one tag of HEAD: with a release cut from an alpha's or beta's
        # commit it could take theirs, so only this tag is left on the commit.
        for other in git("-C", str(checkout), "tag", "--points-at", "HEAD").splitlines():
            if other != tag:
                git("-C", str(checkout), "tag", "--delete", other)
        return build_archive(checkout, tag, directory)


def prepare(github, directory, channel="release"):
    if channel not in CHANNELS:
        raise ValueError(f"Expected a channel of {', '.join(CHANNELS)}")
    everything = release_tags()
    tags = [tag for tag in everything if TAG.fullmatch(tag)]
    if not tags:
        raise ValueError("Expected an existing stable tag to seed versioning")
    latest = tags[0]
    release_source(latest)
    releases = github.releases()
    # A run that stopped part way left a tag without a published release: finish that one first.
    pending = [tag for tag in everything if not releases.get(tag) or releases[tag]["draft"]]
    if len(pending) > 1:
        raise ValueError(f"Several releases are unfinished: {', '.join(pending)}")
    if pending and channel_of(pending[0]) != channel:
        raise ValueError(
            f"{pending[0]} is not published yet: run the publish again as {channel_of(pending[0])}, "
            "or delete its draft release and tag"
        )
    previous = releases.get(latest)
    if latest == LEGACY_RELEASE and (not previous or previous["draft"]):
        raise ValueError(f"Expected the published baseline release {LEGACY_RELEASE}")
    if previous and previous["prerelease"]:
        raise ValueError(f"{latest} is a prerelease")
    if previous and not previous["draft"] and latest != LEGACY_RELEASE:
        previous_assets = {
            asset["name"] for asset in previous["assets"] if asset["state"] == "uploaded"
        }
        # Releases up to v0.13.0 carry the addon's old name.
        archives = {f"BoogiesGuildSuite-{latest}.zip", f"EVILRises-{latest}.zip"}
        if not archives & previous_assets or METADATA not in previous_assets:
            raise ValueError(f"Release {latest} is missing published assets")

    tag = pending[0] if pending else next_tag(tags, channel)
    directory.mkdir(parents=True, exist_ok=True)
    entry = releases.get(tag)
    release = GitHubRelease(github, entry) if entry else None
    filename = f"BoogiesGuildSuite-{tag}.zip"
    archive = release.download(filename, directory) if release else None
    if archive:
        package = validate_archive(archive, tag)
    else:
        if release and not release.is_draft:
            raise ValueError(f"The published release {tag} is missing {filename}")
        if release and any(name != filename for name in release.assets):
            raise ValueError(f"The draft {tag} has assets but is missing {filename}")
        if tag not in everything:
            git("tag", tag)
        package = build_at_tag(tag, directory)
        if not release:
            source = release_source(tag)
            if tag not in everything:
                github.reserve(tag, source)
            release = GitHubRelease(
                github, github.create_draft(tag, source, package.changelog, channel != "release"),
            )
        release.upload(package.archive)

    metadata = release.download(METADATA, directory)
    expected = package.metadata(tag)
    if metadata is None:
        release.upload(write_json(directory / METADATA, expected))
    elif read_json(metadata) != expected:
        raise ValueError("release.json does not match the staged ZIP")
    return release


def publish(github, tag, release_id, directory):
    channel = channel_of(tag)
    if not channel or not re.fullmatch(r"[1-9][0-9]*", release_id):
        raise ValueError("Expected a release, beta or alpha tag and numeric GitHub release ID")
    release_source(tag)
    release = github.release(release_id)
    if release.tag != tag:
        raise ValueError(f"GitHub release {release_id} belongs to {release.tag}, expected {tag}")
    if release.prerelease != (channel != "release"):
        raise ValueError(f"GitHub release {tag} must {'' if channel != 'release' else 'not '}be a prerelease")
    archive = release.download(f"BoogiesGuildSuite-{tag}.zip", directory)
    metadata = release.download(METADATA, directory)
    if not archive or not metadata:
        raise ValueError("The draft must have the staged ZIP and release.json")
    package = validate_archive(archive, tag)
    if read_json(metadata) != package.metadata(tag):
        raise ValueError("release.json does not match the staged ZIP")
    release.publish()
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with Path(summary).open("a", encoding="utf-8") as stream:
            stream.write(
                f"Published [Boogie's Guild Suite {tag}](https://github.com/{github.repository}/releases/tag/{tag})"
                f" as a {channel}. CurseForge packages the tag as a {channel} file.\n"
                f"ZIP SHA-256: `{package.sha256}`\n"
            )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--title", help="Preview the version bump for a PR title")
    parser.add_argument("--channel", choices=CHANNELS, default="release",
                        help="Preview the next tag for this channel")
    parser.add_argument("command", nargs="?", choices=("package", "publish"))
    args = parser.parse_args()
    try:
        if args.title is not None:
            print(release_level(args.title))
        elif not args.command:
            print(next_tag(stable_tags(), args.channel))
        else:
            github = GitHub(os.environ["GITHUB_REPOSITORY"])
            if args.command == "package":
                check_notes(os.environ.get("RELEASE_CHANNEL", "release"))
                release = prepare(github, RELEASE_DIRECTORY, os.environ.get("RELEASE_CHANNEL", ""))
                with Path(os.environ["GITHUB_OUTPUT"]).open("a", encoding="utf-8") as stream:
                    stream.write(f"tag={release.tag}\nrelease_id={release.id}\n")
            else:
                publish(github, os.environ["RELEASE_TAG"], os.environ["RELEASE_ID"], RELEASE_DIRECTORY)
    except (ValueError, OSError, KeyError, BadZipFile, subprocess.SubprocessError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
