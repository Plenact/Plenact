# Publishing Plenact revisions

> **Data-model context — October 24, 2026:** The [current application/data plan](../Strategy/Architecture/Application-Data-Plan.md) supersedes older cloud, ownership and cross-device assumptions below. Model 1.0 is published for iOS/web/Windows; runtime synchronization remains unimplemented. Dated feature/design evidence below retains its original scope.

[CHANGELOG.md](../../CHANGELOG.md) is the source of curated release notes. Each repository version tag has one dated section. [GitHub Releases](https://github.com/Plenact/Plenact/releases) publishes the same entry for readers outside the source tree.

Revision tags describe repository versions. They do not by themselves indicate an App Store release. Historical dates use the tagged commit date because the existing tags do not retain an independent release-publication date.

## While developing

Add concise, user-facing notes under Unreleased. Group related work under Added, Changed, and Fixed; use Maintenance for relevant engineering changes. Describe the final behavior, verify it against the commits, and avoid exposing private data or unfinished implementation claims.

## Preparing a version

Before each TestFlight release, run `./Test/run_resource_health.sh weekly` and complete the [resource review](../Testing/README.md#testflight-resource-check) for the candidate build.

1. Fetch all tags with `git fetch --tags`. Check the current coverage with `python3 Tools/release_notes.py --check`.
2. Move the relevant Unreleased bullets into a dated section such as `## v2.1 — 2026-12-19`. Use the tagged commit’s author date. Include a comparison link when the two revisions share history. Remove the Unreleased section if it would be empty.
3. Review the diff and commit the notes with the release contents. Create the agreed version tag locally on that exact commit. Check the current commit with `git rev-parse HEAD` and the local tag with `git rev-parse 'v2.1^{commit}'`, substituting the new tag.
4. Run the [production gate](../../Test/README.md). Its `release-notes.log` must show complete coverage. Missing tags, missing sections or malformed notes stop the run. A plan-only invocation does not execute the gate.
5. After acceptance, push the reviewed commit and that specific tag. Numeric tags such as `v2.1` or `v2.1.1` trigger publication. Suffix tags such as `v1.7a` are outside this workflow.

## Previewing or publishing an existing tag

Once the workflow and changelog are on the default branch, open **Actions → Publish tagged revision history → Run workflow**. Choose the default branch and enter one existing numeric tag. Leave **publish** unchecked. Read the proposed notes in the run summary and verify the tag against the release history.

To publish after review, run the workflow again on the default branch with the same tag and **publish** checked. It verifies that the remote tag exists, preserves any existing release and passes `--latest=false` for a backfill. Repeat for each missing release individually. The workflow does not upload app binaries or touch TestFlight.

A failed historical run uses the older source if rerun. Use the manual workflow on the default branch to pick up corrections. Do not move or recreate published tags. For a local preview without GitHub access, use the following command from a checkout with all tags.

```sh
python3 Tools/release_notes.py --check --tag v2.1 --output /tmp/plenact-v2.1.md
```

## What is published

Only the matching dated section is published, along with its version date. Unreleased notes and other versions are excluded. The workflow publishes revision notes and a source tag; it does not upload an application binary, submit to the App Store, increment version numbers, or commit source changes.
