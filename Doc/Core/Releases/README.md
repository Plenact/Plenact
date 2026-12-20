# Publishing Plenact revisions

> **Data-model context — October 24, 2026:** The
> [current application/data plan](../Strategy/Architecture/Application-Data-Plan.md) supersedes
> older cloud, ownership and cross-device assumptions below. Model 1.0 is published for
> iOS/web/Windows; runtime synchronization remains unimplemented. Dated feature/design evidence
> below retains its original scope.

[CHANGELOG.md](../../../CHANGELOG.md) is the source of curated release notes. Each repository version
tag has one dated section. [GitHub Releases](https://github.com/Plenact/Plenact/releases) publishes
the same entry for readers outside the source tree.

Revision tags describe repository versions. They do not by themselves indicate an App Store release.
Historical dates use the tagged commit date because the existing tags do not retain an independent
release-publication date.

## While developing

Add concise, user-facing notes under Unreleased. Group related work under Added, Changed, and Fixed;
use Maintenance for relevant engineering changes. Describe the final behavior, verify it against the
commits, and avoid exposing private data or unfinished implementation claims.

## Release operations

See the [release playbook](../../Releases/README.md) for the production gate, automatic publication and previewing historical notes.
