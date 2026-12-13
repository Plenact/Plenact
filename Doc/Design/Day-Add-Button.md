# Day Add button styles

Current implementation reference — December 12, 2026

Open **Account → Settings → Appearance & Studio → Day Add Button** to choose a style. Settings shows inline and floating previews beside each choice and a checkmark for the selected style

The six options are **Soft teal circle**, **Frosted circle**, **Add Card capsule**, **Quiet outlined circle**, **Raised teal button**, and **Make room tab**

**Raised teal button** is the default, including when no preference exists or a stored value is unrecognized. A light upper face, darker lower edge, fine highlight and soft shadow give the filled teal button depth

## Shared controls and geometry

The same artwork component supplies the inline creation control and its floating Day counterpart. Capsule labels follow the new-item kind, so a Note destination says **Add Note**. The Make room tab attaches to the right content edge while floating

The plus stays at 20 points instead of scaling the entire control by two when docking. Circular surfaces are 32 points inline and 48 points floating, within at least a 44-point touch area. Capsule/tab widths are bounded, the floating control clears the footer, and ordinary styles retain a right inset. Existing keyboard/Edit-mode visibility, reduced-motion handling, destination, retained title, and Card/Note context actions remain intact

The preference saves immediately on this device under `Plenact.DayAddButton.style.v1`; changing the visual choice does not alter any Card, Note, List or template
