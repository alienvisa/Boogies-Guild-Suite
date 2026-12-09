import os
import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

from scripts.release import NOTES, build_at_tag, bump, notes_in, notes_problem, prepare, publish, release_level


class ReleaseTests(unittest.TestCase):
    def test_release_levels(self):
        self.assertEqual(release_level('feat(roster): add filters'), 'minor')
        for kind in ('fix', 'chore', 'ci', 'docs'):
            self.assertEqual(release_level(f'{kind}: update addon'), 'patch')
        self.assertEqual(release_level('fix!: change format'), 'major')
        self.assertEqual(release_level('fix: change format', 'BREAKING CHANGE: saved data'), 'major')
        self.assertEqual(release_level('Update README.md'), 'patch')
        self.assertEqual(release_level(''), 'patch')
        self.assertEqual(release_level('Update addon', 'BREAKING CHANGE: saved data'), 'major')

    def test_whats_new_notes_suit_the_release(self):
        base = '{ id = 1, version = "1.2.0", title = "Old",\n'
        head = base + '    { id = 2, version = "1.3.0", title = "New",\n'
        self.assertIsNone(notes_problem('v1.3.0', head, base))
        self.assertIsNone(notes_problem('v1.3.0-beta.2', head, base))
        self.assertIsNone(notes_problem('v1.2.1', base, base))
        self.assertIn('no entries for 1.3.0', notes_problem('v1.3.0', base, base))
        self.assertIn('entries 2 are not marked 2.0.0', notes_problem('v2.0.0', head, base))
        self.assertIn('not marked 1.2.1', notes_problem('v1.2.1', head, base))
        # The first release with the window: its notes are all new.
        self.assertIsNone(notes_problem('v1.3.0', head.replace(base, ''), ''))
        with self.assertRaises(ValueError):
            notes_in(head + '{ id = 2, version = "1.3.0",\n')

    def test_the_addons_whats_new_notes_are_well_formed(self):
        root = Path(__file__).resolve().parents[1]
        text = (root / NOTES).read_text(encoding='utf-8')
        notes = notes_in(text)
        ids = [int(id) for id in notes]
        self.assertEqual(ids, list(range(1, len(ids) + 1)))
        self.assertEqual(len(re.findall(r'^\s*\{ id = ', text, re.MULTILINE)), len(ids))
        self.assertTrue(all(version.endswith('.0') for version in notes.values()))

    def test_versions_reset_lower_components(self):
        self.assertEqual(bump('v0.4.4', 'patch'), 'v0.4.5')
        self.assertEqual(bump('v0.4.4', 'minor'), 'v0.5.0')
        self.assertEqual(bump('v0.4.4', 'major'), 'v1.0.0')

    def test_tag_allocation_from_main_history(self):
        root = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as repo:
            def git(*args):
                subprocess.run(['git', *args], cwd=repo, check=True, capture_output=True)

            def version():
                return subprocess.check_output(
                    [sys.executable, '-B', '-m', 'scripts.release'], cwd=repo, text=True,
                    env={**os.environ, 'PYTHONPATH': str(root)},
                ).strip()

            git('init')
            git('config', 'user.email', 'test@example.com')
            git('config', 'user.name', 'Release Test')
            git('commit', '--allow-empty', '-m', 'Historical release')
            git('tag', 'v0.4.4')
            git('commit', '--allow-empty', '-m', 'Update README.md')
            git('commit', '--allow-empty', '-m', 'Update README.md')
            self.assertEqual(version(), 'v0.4.5')
            base = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=repo, text=True).strip()
            git('switch', '-c', 'feature')
            git('commit', '--allow-empty', '-m', 'Work in progress')
            git('switch', '--detach', base)
            git('merge', '--no-ff', 'feature',
                '-m', 'Merge pull request #1 from alienvisa/CI-pipeline',
                '-m', 'feat: add CI pipeline')
            self.assertEqual(version(), 'v0.5.0')
            git('tag', 'v0.5.0')
            self.assertEqual(version(), 'v0.5.0')
            git('branch', 'custom-merge')
            git('commit', '--allow-empty', '-m', 'Edited squash title')
            self.assertEqual(version(), 'v0.5.1')
            git('switch', 'custom-merge')
            git('commit', '--allow-empty', '-m', 'Update documentation')
            git('switch', '--detach', 'v0.5.0')
            git('merge', '--no-ff', 'custom-merge', '-m', 'Merge documentation changes')
            self.assertEqual(version(), 'v0.5.1')

    def test_beta_and_alpha_tags_count_up_toward_the_next_release(self):
        root = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as repo:
            def git(*args):
                subprocess.run(['git', *args], cwd=repo, check=True, capture_output=True)

            def version(channel):
                result = subprocess.run(
                    [sys.executable, '-B', '-m', 'scripts.release', '--channel', channel], cwd=repo,
                    env={**os.environ, 'PYTHONPATH': str(root)}, capture_output=True, text=True,
                )
                return result.stdout.strip() if result.returncode == 0 else result.stderr.strip()

            git('init')
            git('config', 'user.email', 'test@example.com')
            git('config', 'user.name', 'Release Test')
            git('commit', '--allow-empty', '-m', 'Historical release')
            git('tag', 'v0.5.0')
            self.assertIn('Nothing to publish', version('beta'))
            self.assertEqual(version('release'), 'v0.5.0')
            git('commit', '--allow-empty', '-m', 'feat: new board')
            self.assertEqual(version('release'), 'v0.6.0')
            self.assertEqual(version('beta'), 'v0.6.0-beta.1')
            git('tag', 'v0.6.0-beta.1')
            self.assertEqual(version('beta'), 'v0.6.0-beta.1')
            git('commit', '--allow-empty', '-m', 'fix: board typo')
            self.assertEqual(version('beta'), 'v0.6.0-beta.2')
            self.assertEqual(version('alpha'), 'v0.6.0-alpha.1')
            self.assertEqual(version('release'), 'v0.6.0')

    def test_the_packaging_copy_holds_only_the_tag_being_built(self):
        with tempfile.TemporaryDirectory() as repo:
            def git(*args):
                subprocess.run(['git', *args], cwd=repo, check=True, capture_output=True)

            git('init')
            git('config', 'user.email', 'test@example.com')
            git('config', 'user.name', 'Release Test')
            git('remote', 'add', 'origin', 'https://example.invalid/repo.git')
            git('commit', '--allow-empty', '-m', 'feat: board')
            git('tag', 'v0.6.0-alpha.1')
            git('tag', 'v0.6.0-beta.1')
            git('tag', 'v0.6.0')
            seen = {}

            def build(checkout, tag, _directory):
                seen[tag] = subprocess.check_output(
                    ['git', 'tag', '--points-at', 'HEAD'], cwd=checkout, text=True,
                ).split()

            cwd = os.getcwd()
            os.chdir(repo)
            try:
                with patch('scripts.release.build_archive', side_effect=build):
                    build_at_tag('v0.6.0', Path(repo) / '.release')
            finally:
                os.chdir(cwd)
            self.assertEqual(seen, {'v0.6.0': ['v0.6.0']})
            left = subprocess.check_output(['git', 'tag'], cwd=repo, text=True).split()
            self.assertEqual(sorted(left), ['v0.6.0', 'v0.6.0-alpha.1', 'v0.6.0-beta.1'])

    def test_successor_resumes_the_pending_draft_from_its_tag(self):
        github = Mock()
        github.releases.return_value = {'v0.4.5': {
            'id': 42, 'tag_name': 'v0.4.5', 'draft': True, 'prerelease': False, 'assets': [],
        }}
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder)
            package = Mock(archive=directory / 'BoogiesGuildSuite-v0.4.5.zip')
            package.metadata.return_value = {'releases': []}
            with (
                patch('scripts.release.release_tags', return_value=['v0.4.5']),
                patch('scripts.release.next_tag') as next_tag,
                patch('scripts.release.git', side_effect=['tagged-sha', 'head-sha\ntagged-sha']),
                patch('scripts.release.build_at_tag', return_value=package) as build,
                patch('scripts.release.GitHubRelease.upload') as upload,
            ):
                release = prepare(github, directory)
            self.assertEqual(release.tag, 'v0.4.5')
            build.assert_called_once_with('v0.4.5', directory)
            self.assertEqual(upload.call_count, 2)
            next_tag.assert_not_called()
        github.reserve.assert_not_called()
        github.create_draft.assert_not_called()

    def test_staging_uses_create_response_before_the_release_appears_in_the_list(self):
        github = Mock()
        github.releases.return_value = {
            'v0.4.4': {'draft': False, 'prerelease': False},
        }
        github.create_draft.return_value = {
            'id': 42, 'tag_name': 'v0.5.0', 'draft': True, 'prerelease': False, 'assets': [],
        }
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder)
            package = Mock(archive=directory / 'BoogiesGuildSuite-v0.5.0.zip', changelog='notes')
            package.metadata.return_value = {'releases': []}
            with (
                patch('scripts.release.release_tags', return_value=['v0.4.4']),
                patch('scripts.release.next_tag', return_value='v0.5.0'),
                patch('scripts.release.git', return_value='source-sha'),
                patch('scripts.release.build_at_tag', return_value=package),
                patch('scripts.release.GitHubRelease.upload') as upload,
            ):
                release = prepare(github, directory)
            self.assertEqual(release.id, 42)
            self.assertEqual(upload.call_count, 2)
        github.releases.assert_called_once_with()
        github.create_draft.assert_called_once_with('v0.5.0', 'source-sha', 'notes', False)

    def test_a_beta_is_staged_as_a_prerelease_draft(self):
        github = Mock()
        github.releases.return_value = {'v0.4.4': {'draft': False, 'prerelease': False}}
        github.create_draft.return_value = {
            'id': 43, 'tag_name': 'v0.5.0-beta.1', 'draft': True, 'prerelease': True, 'assets': [],
        }
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder)
            package = Mock(archive=directory / 'BoogiesGuildSuite-v0.5.0-beta.1.zip', changelog='notes')
            package.metadata.return_value = {'releases': []}
            with (
                patch('scripts.release.release_tags', return_value=['v0.4.4']),
                patch('scripts.release.next_tag', return_value='v0.5.0-beta.1') as next_tag,
                patch('scripts.release.git', return_value='source-sha'),
                patch('scripts.release.build_at_tag', return_value=package),
                patch('scripts.release.GitHubRelease.upload'),
            ):
                release = prepare(github, directory, 'beta')
        next_tag.assert_called_once_with(['v0.4.4'], 'beta')
        github.reserve.assert_called_once_with('v0.5.0-beta.1', 'source-sha')
        github.create_draft.assert_called_once_with('v0.5.0-beta.1', 'source-sha', 'notes', True)
        self.assertTrue(release.prerelease)

    def test_an_unfinished_release_of_another_channel_blocks_a_new_one(self):
        github = Mock()
        github.releases.return_value = {
            'v0.4.4': {'draft': False, 'prerelease': False},
            'v0.5.0-alpha.1': {'draft': True, 'prerelease': True},
        }
        with (
            patch('scripts.release.release_tags', return_value=['v0.5.0-alpha.1', 'v0.4.4']),
            patch('scripts.release.release_source', return_value='tagged-sha'),
            patch('scripts.release.next_tag') as next_tag,
            self.assertRaisesRegex(ValueError, 'v0.5.0-alpha.1 is not published yet: run the publish again as alpha'),
        ):
            prepare(github, Path('unused'), 'release')
        next_tag.assert_not_called()

    def test_a_channel_must_be_chosen(self):
        with self.assertRaisesRegex(ValueError, 'release, beta, alpha'):
            prepare(Mock(), Path('unused'), '')

    def test_published_release_without_metadata_cannot_be_the_version_baseline(self):
        github = Mock()
        github.releases.return_value = {
            'v0.4.5': {'draft': False, 'prerelease': False, 'assets': [
                {'name': 'BoogiesGuildSuite-v0.4.5.zip', 'state': 'uploaded'},
            ]},
        }
        with (
            patch('scripts.release.release_tags', return_value=['v0.4.5']),
            patch('scripts.release.release_source', return_value='tagged-sha'),
            self.assertRaisesRegex(ValueError, 'Release v0.4.5 is missing published assets'),
        ):
            prepare(github, Path('unused'))
        github.reserve.assert_not_called()

    def test_a_release_under_the_old_name_is_complete(self):
        github = Mock()
        github.releases.return_value = {
            'v0.4.5': {'draft': False, 'prerelease': False, 'assets': [
                {'name': name, 'state': 'uploaded'}
                for name in ('EVILRises-v0.4.5.zip', 'release.json')
            ]},
        }
        with (
            patch('scripts.release.release_tags', return_value=['v0.4.5']),
            patch('scripts.release.release_source', return_value='tagged-sha'),
            # Reaching the next version means the published assets were accepted.
            patch('scripts.release.next_tag', side_effect=LookupError),
            self.assertRaises(LookupError),
        ):
            prepare(github, Path('unused'))

    def draft(self, directory, staged, tag='v0.5.0', prerelease=False):
        github = Mock()
        github.release.return_value.tag = tag
        github.release.return_value.prerelease = prerelease
        metadata = directory / 'release.json'
        metadata.write_text(json.dumps({'releases': staged}), encoding='utf-8')
        github.release.return_value.download.side_effect = [
            directory / f'BoogiesGuildSuite-{tag}.zip', metadata,
        ]
        return github

    def test_publish_makes_a_beta_live_as_a_prerelease_only(self):
        for tag, prerelease, ok in (
            ('v0.5.0-beta.1', True, True), ('v0.5.0-beta.1', False, False), ('v0.5.0', True, False),
        ):
            with tempfile.TemporaryDirectory() as folder:
                directory = Path(folder)
                github = self.draft(directory, [], tag, prerelease)
                package = Mock(sha256='b' * 64)
                package.metadata.return_value = {'releases': []}
                with (
                    patch.dict(os.environ, {'GITHUB_STEP_SUMMARY': ''}),
                    patch('scripts.release.git', side_effect=['tagged-sha', 'new-head\ntagged-sha']),
                    patch('scripts.release.validate_archive', return_value=package),
                ):
                    if ok:
                        publish(github, tag, '42', directory)
                    else:
                        with self.assertRaisesRegex(ValueError, 'prerelease'):
                            publish(github, tag, '42', directory)
            self.assertEqual(github.release.return_value.publish.called, ok, tag)

    def test_publish_makes_the_verified_draft_live(self):
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder)
            github = self.draft(directory, [])
            package = Mock(sha256='b' * 64)
            package.metadata.return_value = {'releases': []}
            with (
                patch.dict(os.environ, {'GITHUB_STEP_SUMMARY': ''}),
                patch('scripts.release.git', side_effect=['tagged-sha', 'new-head\ntagged-sha']),
                patch('scripts.release.validate_archive', return_value=package),
            ):
                publish(github, 'v0.5.0', '42', directory)
        github.release.assert_called_once_with('42')
        github.release.return_value.publish.assert_called_once_with()

    def test_publish_refuses_a_draft_whose_metadata_does_not_match(self):
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder)
            github = self.draft(directory, ['stale'])
            package = Mock(sha256='b' * 64)
            package.metadata.return_value = {'releases': []}
            with (
                patch('scripts.release.git', side_effect=['tagged-sha', 'new-head\ntagged-sha']),
                patch('scripts.release.validate_archive', return_value=package),
                self.assertRaisesRegex(ValueError, 'does not match'),
            ):
                publish(github, 'v0.5.0', '42', directory)
        github.release.return_value.publish.assert_not_called()
