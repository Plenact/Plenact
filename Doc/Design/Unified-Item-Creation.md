# One full Card/Note creation experience

> **Data-model context — October 24, 2026:** The [current application/data plan](../Strategy/Architecture/Application-Data-Plan.md) supersedes older cloud, ownership and cross-device assumptions below. Model 1.0 is published for iOS/web/Windows; runtime synchronization remains unimplemented. Dated feature/design evidence below retains its original scope.

All Add card / New Card routes now use QuickNoteComposer, the shared full-size
Card/Note editor. The old NewKanbanCardSheet form is removed. Board columns,
focused Day/List footers, and their list-action Add commands use ListItemComposer,
a destination-scoped adapter rather than another form. Personal List/directory
Note creation also adapts to this same editor, starting in Note mode.

The common editor supports switching Card/Note, rich text, subtitle for Cards,
attachments, keyboard checklist insertion, start/stop dates, and the existing
capture/template features. Personal destinations map through stable owner UUIDs;
their local numeric list IDs are never used as cross-collection identities.

List-scoped routes retain their fixed target and existing owner/list text draft
keys. Text drafts survive view reconstruction/interrupted dismissal; explicit
Cancel, keyboard Exit, and successful Add clear them. Failure leaves the complete
live editor and media draft open. Optional dates, checklist actions, item kind,
and attachments travel in QuickCaptureSubmission without being discarded.

Creation allocates IDs beyond active and retained records. Board and Day routes
commit owner snapshots before publishing or requesting scroll-to-new-item.
Attachment preparation uses the existing rollback-aware media transaction. Blank,
stale, archived, wrong-destination, and invalid-schedule submissions do not create
records. Existing list defaults and new-card appearance preferences still apply.

Validation covers full-submission materialization, Note/Card differences, personal
List checklist/date retention, invalid schedule rejection, live text draft editing,
shared composer rendering, and media rollback behavior.

## New Card keyboard progression — December 18, 2026

The Card title and optional context fields show a Next return key. A keyboard Return moves title → context → rich-text body without inserting a newline or creating an item. Native plain-text inputs distinguish a Return from a multiline paste, retaining pasted title/body/checklist text for the existing structured-capture parser. The body retains ordinary multiline editing. Hosted coverage verifies both focus transitions, text preservation, and no creation callback.
