import unittest
from unittest.mock import Mock

from scripts import publish_release


def release(draft):
    github = Mock(repository="alienvisa/Boogies-Guild-Suite")
    entry = {"id": 42, "tag_name": "v0.4.5", "draft": draft, "prerelease": False, "assets": []}
    return github, publish_release.GitHubRelease(github, entry)


class PublishTests(unittest.TestCase):
    def test_publishing_a_draft_makes_it_live(self):
        github, draft = release(True)
        draft.publish()
        github.command.assert_called_once_with(
            "api", "repos/alienvisa/Boogies-Guild-Suite/releases/42",
            "--method", "PATCH", "-F", "draft=false",
        )

    def test_a_published_release_is_left_alone(self):
        github, published = release(False)
        published.publish()
        github.command.assert_not_called()

    def test_a_published_release_takes_no_new_assets(self):
        github, published = release(False)
        with self.assertRaisesRegex(ValueError, "published release"):
            published.upload(Mock(name="release.json"))
        github.command.assert_not_called()

    def test_prereleases_are_refused(self):
        with self.assertRaisesRegex(ValueError, "prerelease"):
            publish_release.GitHubRelease(Mock(), {
                "id": 42, "tag_name": "v0.4.5", "draft": True, "prerelease": True, "assets": [],
            })
