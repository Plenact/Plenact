"""Regression coverage for curated release-note extraction."""

import unittest

from release_notes import entries, validate_coverage


class ReleaseNotesTests(unittest.TestCase):
    def test_sections_do_not_leak_into_adjacent_releases(self):
        sections = entries(
            '# History\n\n## Unreleased\n\n- Future only\n\n'
            '## v1.1 — 2026-10-18\n\n### Added\n\n- New release only\n\n'
            '## v1.0 — 2026-10-16\n\n### Fixed\n\n- Old release only\n'
        )
        self.assertEqual(sections['v1.1'][0], '2026-10-18')
        self.assertIn('New release only', sections['v1.1'][1])
        self.assertNotIn('Future only', sections['v1.1'][1])
        self.assertNotIn('Old release only', sections['v1.1'][1])

    def test_only_numeric_release_tags_need_notes(self):
        tags = {"v1.7", "v1.9", "v2.1.1", "v1.7a", "user-data-model-v1.0"}
        self.assertEqual(validate_coverage(tags, dict.fromkeys(["v1.7", "v1.9", "v2.1.1", "Unreleased"])), 3)

    def test_missing_notes_and_absent_tags_are_both_reported(self):
        with self.assertRaisesRegex(ValueError, r"CHANGELOG.md sections for v1.5, v2.1.*No local tag for v1.8"):
            validate_coverage({"v1.5", "v2.1"}, {"v1.8": None})
        with self.assertRaisesRegex(ValueError, "git fetch --tags"):
            validate_coverage(set(), {"Unreleased": None})

    def test_malformed_heading_cannot_leak_into_the_previous_release(self):
        with self.assertRaisesRegex(ValueError, "Invalid changelog section"):
            entries("## v2.1 — 2026-12-19\n- First\n## v2.0 - 2026-12-19\n- Other")

    def test_duplicate_versions_are_rejected(self):
        with self.assertRaisesRegex(ValueError, 'Duplicate'):
            entries('## v1.0 — 2026-10-16\n- One\n## v1.0 — 2026-10-16\n- Two\n')

    def test_missing_or_invalid_dates_are_rejected(self):
        for heading in ['## v1.0', '## v1.0 — 2026-02-30']:
            with self.subTest(heading=heading), self.assertRaises(ValueError):
                entries(heading + '\n- A change\n')

    def test_empty_version_notes_are_rejected(self):
        with self.assertRaisesRegex(ValueError, 'Missing release details'):
            entries('## v1.0 — 2026-10-16\n\n### Added\n')


if __name__ == '__main__':
    unittest.main()
