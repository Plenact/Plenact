# Structured Card capture

A multiline new Card title can describe one Card and its checklist

```text
Plan a relaxed evening
Leave room for a quiet finish to the day
-Pick up groceries
- Make dinner
-Call someone I miss
```

This creates **Plan a relaxed evening**, with **Leave room for a quiet finish to the day** as its description and one **Actions** checklist containing the three listed items

## Rules

- The first nonblank line supplies the title, except when every nonblank line is a checklist item
- A single leading hyphen marks a checklist line, with or without a space after it
- Checklist lines are removed from the description; item order and duplicates are retained
- Remaining prose and paragraph spacing supply the description
- A bare hyphen and double-hyphen lines remain prose
- Separately entered description text is appended after the captured prose; existing rich-text formatting is retained
- Separately entered action titles are appended to the captured Actions checklist
- Two or more consecutive positive numbers followed by a period or closing parenthesis, whitespace and text create a Numbered checklist. Blank lines can separate items. Isolated numbers and decimal values stay intact
- A numbered run at the beginning uses **Checklist** as the title. In the description field the existing title is preserved. If both bullets and numbered runs occur, the combined Actions checklist uses Numbered style
- The numbers come from the current item positions. The original numeric prefixes are removed

Ordinary multiline Card entries without checklist lines retain the existing one-Card-per-line quick-capture behavior. Notes retain first-line-title/body parsing, without converting their body bullets to checklists. Existing Card title edits and divider creation do not use this new interpretation

## Creation paths

Parsing lives in the shared List item factory, used by inline capture, the new-item composer, Week toolbar capture, and personal Library creation. A structured submission creates one identity and one record; capture scheduling, location, subtitle, icon, attachments, destination validation and checked-save behavior remain owned by the existing creation path


## Checklist-only entries

If every nonblank line begins with a single hyphen and contains item text, every line becomes an Actions checklist item, including the first. The Card receives the editable title **Checklist** and keeps any separately supplied description. This also supports a single dash-prefixed item; blank lines are ignored and duplicates stay in order


## Lists in the new Card description

Dash-prefixed lines and numbered runs in the new Card’s description field also become Actions checklist items when the Card is created. The separately entered Card title stays unchanged. Remaining prose stays in the description, retaining rich-text formatting

If the title, description, and Small steps fields each supply items, they are combined into one Actions checklist in that order. Notes and existing Card description edits keep their text unchanged

The checklist **Add item** control uses a native multiline text view to preserve pasted separators before the existing line splitter runs. A multiline paste creates separate items in one checked save; Return still submits a normal entry. Existing item titles retain their pasted text, including any hyphen prefix

## Try numbered capture

Paste this into the New Card title field.

    Prepare for release
    Before Friday
    1. Review open issues
    2. Run the tests
    3. Publish to TestFlight

The Card keeps “Before Friday” as its description. **Actions** contains three numbered items. In an existing checklist, paste into **Add item**. An empty Standard checklist switches to Numbered for a numbered run. Populated lists and Steps keep their selected style.
