# Creating labels from a Library filter

New Library filter and Edit filter include a Create a label section near the top, before the existing-label list. Enter a name, choose a color/category, then use Create and select label. The resulting stable label identity is selected in the filter draft automatically, and the label search is cleared so it remains visible in the label list.

Creation reloads the latest shared catalog before adding a label. Whitespace is trimmed; empty names and missing categories are rejected. Case-insensitive matching names select the existing label without changing its color, category or identity. An empty catalog receives a Custom category when needed.

Create and select label is a separate explicit catalog action: the reusable label remains saved even if the user subsequently cancels the filter. This is explained in the form footer. The filter itself is saved only through its existing Save action. Failures leave the filter editor open; merely rendering the view creates neither a label nor a filter.

Acceptance: create a uniquely named label and verify it is selected; save the filter and assign that label to a Card/Note to verify matching. Try an existing name with different capitalization, a whitespace-only name, and a new label followed by filter cancellation. Confirm the label remains reusable and the cancelled filter is absent. Existing filters expose the same creation controls.

Verification: five focused tests passed with zero failures in `/private/tmp/plenact-filter-create-label.xcresult`, covering creation, stable-identity reuse, validation, empty catalogs, live matching, no-write rendering and existing invalid-filter persistence checks. The final section placement was moved above the label list for discoverability and the app was rebuilt afterward. End-to-end Create/Cancel/Save interaction remains a device acceptance check.
