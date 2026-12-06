"""Stage and publish a single release on GitHub."""

import json
import subprocess
from urllib.parse import urlencode


METADATA = "release.json"


def write_json(path, value):
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8")
    temporary.replace(path)
    return path


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


class GitHub:
    def __init__(self, repository):
        self.repository = repository

    def command(self, *args, binary=False, payload=None):
        result = subprocess.run(
            ["gh", *args], check=True, stdout=subprocess.PIPE,
            input=json.dumps(payload).encode("utf-8") if payload is not None else None,
            timeout=120,
        )
        return result.stdout if binary else result.stdout.decode("utf-8")

    def releases(self):
        pages = json.loads(self.command(
            "api", f"repos/{self.repository}/releases", "--paginate", "--slurp",
        ))
        return {entry["tag_name"]: entry for page in pages for entry in page}

    def reserve(self, tag, sha):
        # An annotated tag carries a date: where a release shares a commit with an earlier beta or
        # alpha, packagers (CurseForge's webhook among them) take the newest tag of the commit.
        annotated = json.loads(self.command(
            "api", f"repos/{self.repository}/git/tags", "--method", "POST", "--input", "-",
            payload={"tag": tag, "message": f"Boogie's Guild Suite {tag}", "object": sha, "type": "commit"},
        ))
        self.command(
            "api", f"repos/{self.repository}/git/refs",
            "-f", f"ref=refs/tags/{tag}", "-f", f"sha={annotated['sha']}",
        )

    def create_draft(self, tag, source, changelog, prerelease=False):
        return json.loads(self.command(
            "api", f"repos/{self.repository}/releases", "--method", "POST", "--input", "-",
            payload={
                "tag_name": tag,
                "target_commitish": source,
                "name": f"Boogie's Guild Suite {tag}",
                "body": changelog,
                "draft": True,
                # Betas and alphas are prereleases, so GitHub never shows one as the latest.
                "prerelease": prerelease,
            },
        ))

    def release(self, release_id):
        return GitHubRelease(self, json.loads(self.command(
            "api", f"repos/{self.repository}/releases/{release_id}",
        )))


class GitHubRelease:
    def __init__(self, github, entry):
        self.github = github
        self.id = entry["id"]
        self.tag = entry["tag_name"]
        self.is_draft = entry["draft"]
        self.prerelease = entry["prerelease"]
        self.assets = {asset["name"]: asset for asset in entry["assets"]}

    def download(self, name, directory):
        asset = self.assets.get(name)
        if not asset or asset["state"] != "uploaded":
            return None
        path = directory / name
        path.write_bytes(self.github.command(
            "api", f"repos/{self.github.repository}/releases/assets/{asset['id']}",
            "--header", "Accept: application/octet-stream", binary=True,
        ))
        return path

    def upload(self, path):
        if not self.is_draft:
            raise ValueError(f"Cannot add assets to the published release {self.tag}")
        asset = self.assets.get(path.name)
        if asset and asset["state"] == "starter":
            self.delete_asset(asset)
        endpoint = f"https://uploads.github.com/repos/{self.github.repository}/releases/{self.id}/assets"
        self.assets[path.name] = json.loads(self.github.command(
            "api", f"{endpoint}?{urlencode({'name': path.name})}",
            "--method", "POST", "--header", "Content-Type: application/octet-stream",
            "--input", str(path),
        ))

    def delete_asset(self, asset):
        self.github.command(
            "api", "--method", "DELETE",
            f"repos/{self.github.repository}/releases/assets/{asset['id']}",
        )

    def publish(self):
        if self.is_draft:
            self.github.command(
                "api", f"repos/{self.github.repository}/releases/{self.id}",
                "--method", "PATCH", "-F", "draft=false",
            )
