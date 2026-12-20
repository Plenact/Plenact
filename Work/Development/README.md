# Local development profile defaults

`SavedPlaces.local.json` and `SavedPlaces.local.xcconfig` are optional, local to this checkout, and ignored by Git. The JSON schema is:

```json
{
  "version": 1,
  "profileName": "Example User",
  "places": [
    { "name": "Home", "address": "12 Example Street, Exampleville" }
  ]
}
```

Enable it locally with `SavedPlaces.local.xcconfig` containing:

```xcconfig
PLENACT_DEVELOPMENT_PLACES_INPUT = $(SRCROOT)/Work/Development/SavedPlaces.local.json
```

The automated QA runner substitutes [a synthetic fixture](../../Test/BugFixes/Fix07Places.example.json) for local inputs. Keep the original profile photo at `Media/User/Profile Shot.jpg` outside version control. Ignoring the files does not remove previously committed copies from history.

The tracked Debug configuration optionally includes that override. Without it, a harmless README input keeps other checkouts buildable. Xcode’s script sandbox stays enabled and reads only the declared input. Release always uses the README input, so private configuration is not read

The build phase copies JSON into Debug builds only. Release builds remove the resource, and the Release profile-save path never reads or applies it. A missing file is fine

Defaults apply only when a new profile is saved with a matching name (ignoring case and repeated whitespace), and only if no saved places were already entered. Editing an existing profile, changing its name, or removing all saved places never reapplies defaults. App reinstalls can receive them again when a fresh matching profile is created from a new Debug build

To turn this temporary shortcut off, remove `SavedPlaces.local.xcconfig` and rebuild. You can then remove the local JSON too. Existing saved profile data remains unchanged. Keep private addresses out of committed source and documentation


Optional `profileAliases` adds alternate matching names. `templatePlaces` maps Jmr Card titles to names in the profile’s current saved places, and `templateAddresses` supplies direct private development-only addresses. For matching profiles, these are applied to a copy of Jmr before normal preview/application and default new-Week generation. Other templates, locked items, authored location overrides, stored template records, and existing Weeks are left alone. Current Saved places addresses take precedence; removing a named place stops that mapping from being used

The optional `avatarPhotoBase64` field contains JPEG bytes encoded as Base64. Matching new Debug profiles use this photo only when no photo was selected. Existing profiles keep their chosen photo. The image data stays in the ignored local configuration and is excluded from Release builds.
