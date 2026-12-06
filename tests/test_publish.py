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

    def test_a_tag_is_reserved_as_an_annotated_tag(self):
        github = Mock(repository="alienvisa/Boogies-Guild-Suite")
        github.command.side_effect = ['{"sha": "tag-object"}', ""]
        publish_release.GitHub.reserve(github, "v0.4.5", "commit-sha")
        made, ref = github.command.call_args_list
        self.assertEqual(made.args[1], "repos/alienvisa/Boogies-Guild-Suite/git/tags")
        self.assertEqual(made.kwargs["payload"]["object"], "commit-sha")
        self.assertEqual(made.kwargs["payload"]["tag"], "v0.4.5")
        self.assertIn("sha=tag-object", ref.args)
        self.assertIn("ref=refs/tags/v0.4.5", ref.args)

    def test_betas_and_alphas_are_prereleases(self):
        github = Mock()
        beta = publish_release.GitHubRelease(github, {
            "id": 42, "tag_name": "v0.4.5-beta.1", "draft": True, "prerelease": True, "assets": [],
        })
        self.assertTrue(beta.prerelease)
        github.command.return_value = '{"id": 43}'
        publish_release.GitHub.create_draft(github, "v0.4.5-beta.1", "sha", "notes", True)
        self.assertTrue(github.command.call_args.kwargs["payload"]["prerelease"])
        publish_release.GitHub.create_draft(github, "v0.4.5", "sha", "notes")
        self.assertFalse(github.command.call_args.kwargs["payload"]["prerelease"])
