// -------------------------------------------------------------------------------------------------
// @file       RichTextEditor.swift
// @brief      Rich-text serialization and native editing bridge
// @details    Preserves attributed runs and plain-text access while coordinating focus and
//             selection through the active editor bindings
//
// -------------------------------------------------------------------------------------------------
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers


// Rich text remains in the existing string fields, with a versioned, portable run representation.
// Ordinary text stays ordinary text; legacy descriptions and comments need no migration


///
/// Encodes and decodes Plenact's retained rich text
///
/// @section    Purpose
///     Converts between stored runs, attributed editing content, and plain text while supporting
///     the versioned string prefix
///
enum PlanRichText
{
    static let prefix = "plenact-rich-v1:"      /* Leading lookup or display text */


    ///
    /// Represents one stored run of rich text
    ///
    /// @section    Purpose
    ///     Retains writing and optional font, color, bold, and italic attributes independently of
    ///     UIKit editor state
    ///
    struct Run: Codable, Equatable
    {
        var text:     String                    /* Text being processed        */
        var bold:     Bool    = false           /* Text weight choice          */
        var italic:   Bool    = false           /* Inherited subtitle emphasis */
        var color:    String? = nil             /* Resolved color value        */
        var fontName: String? = nil             /* Font name                   */
        var imageFileName: String? = nil
        var imageWidth: Double? = nil
        var imageAlignment: String? = nil
        var fontSize: Double? = nil
        var destination: String? = nil             /* Website or owner-qualified item */
    }

    static let colors: [(String, UIColor)] = [                                  /* Colors used by this appearance */
        ("Default", .label), ("Blue", .systemBlue), ("Green", .systemGreen),
        ("Orange", .systemOrange), ("Purple", .systemPurple), ("Red", .systemRed)
    ]


    ///
    /// @fcn        PlanRichText.runs(_:)
    /// @brief      Decode Plenact's optional rich-text run representation
    /// @details    Requires the stored prefix and valid base64 JSON; ordinary text or invalid
    ///             encoded data returns nil
    ///
    /// @param[in]  value  Stored or user-entered text to decode, inspect, or display
    ///
    /// @return     ([Run]?) decoded formatting runs, or nil for ordinary text or an invalid encoded
    ///             representation
    ///
    static func runs(_ value: String) -> [Run]?
    {
        guard value.hasPrefix(prefix), let data = Data(base64Encoded: String(value.dropFirst(prefix.count))) else
        {
            return nil
        }

        return try? JSONDecoder().decode([Run].self, from: data)
    }


    ///
    /// @fcn        PlanRichText.plain(_:)
    /// @brief      Return the plain text represented by a stored rich-text value
    /// @details    Concatenates decoded runs when present and otherwise returns the original value
    ///             unchanged
    ///
    /// @param[in]  value  Stored or user-entered text to decode, inspect, or display
    ///
    /// @return     (String) concatenated run text, or the original value when no rich-text
    ///             representation decodes
    ///
    static func plain(_ value: String) -> String
    {
        runs(value)?.map { $0.imageFileName == nil ? $0.text : "[Image]" }.joined() ?? value
    }


    ///
    /// @fcn        PlanRichText.attributed(_:)
    /// @brief      Build UIKit attributed text from the stored representation
    /// @details    Applies supported font traits, bounded sizes, and named colors while retaining
    ///             metadata needed for later round-trip encoding
    ///
    /// @param[in]  value  Stored or user-entered text to decode, inspect, or display
    ///
    /// @return     (NSAttributedString) UIKit text carrying supported formatting and round-trip
    ///             metadata
    ///
    static func attributed(_ value: String) -> NSAttributedString
    {
        let result = NSMutableAttributedString(string: "")      /* Result being assembled */

        for run in runs(value) ?? [Run(text: value)]
        {
            if let file = run.imageFileName
            {
                result.append(PlanInlineImageAttachment(fileName: file, fraction: run.imageWidth,
                                                        alignment: run.imageAlignment).richValue)
                continue
            }
            var traits: UIFontDescriptor.SymbolicTraits = []    /* Native display traits */

            if run.bold
            {
                traits.insert(.traitBold)
            }

            if run.italic
            {
                traits.insert(.traitItalic)
            }

            let base = UIFont.preferredFont(forTextStyle: .body)        /* Base value before overrides */
            let size = run.fontSize.map                                 /* Content or layout size      */
            {
                CGFloat(min(48, max(10, $0)))
            }
            ?? base.pointSize
            let font =                  /* Resolved text font */
            run.fontName == "System"
            ? UIFont.systemFont(ofSize: size)
            : (run.fontName.flatMap
                {
                    UIFont(name: $0, size: size)
                }
                ?? base.withSize(size))
            let styledFont = UIFont(                                    /* Styled font              */
                descriptor: font.fontDescriptor.withSymbolicTraits(traits) ?? font.fontDescriptor, size: font.pointSize)
            var attributes: [NSAttributedString.Key: Any] =             /* Attributed-text settings */
                [.font: styledFont, .foregroundColor: UIColor.label]

            if let name = run.color, let color = colors.first(where:
                {
                    $0.0 == name
                })?.1
            {
                attributes[.foregroundColor] = color
                attributes[NSAttributedString.Key("PlenactColor")] = name
            }

            if let name = run.fontName
            {
                attributes[NSAttributedString.Key("PlenactFontName")] = name
            }

            if let size = run.fontSize
            {
                attributes[NSAttributedString.Key("PlenactFontSize")] = size
            }

            if let link = DescriptionLink.valid(run.destination) {
                attributes[DescriptionLink.key] = link
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
                attributes[.foregroundColor] = UIColor.link
            }
            result.append(NSAttributedString(string: run.text, attributes: attributes))
        }

        return result
    }


    ///
    /// @fcn        PlanRichText.encode(_:)
    /// @brief      Encode supported attributed formatting for persistence
    /// @details    Enumerates attribute runs and uses sorted-key base64 JSON only when formatting
    ///             exists; plain text and failed encoding fall back to the original string
    ///
    /// @param[in]  value  Attributed content whose supported formatting should be encoded
    ///
    /// @return     (String) prefixed base64 run JSON when formatting is present, otherwise the
    ///             plain string
    ///
    static func encode(_ value: NSAttributedString) -> String
    {
        var runs: [Run] = []    /* Attributed-text runs */

        value.enumerateAttributes(in: NSRange(location: 0, length: value.length))
        {
            attributes, range, _ in

            let traits =                                                                /* Native display traits */
                (attributes[.font] as? UIFont)?.fontDescriptor.symbolicTraits ?? []

            let photo = attributes[.attachment] as? PlanInlineImageAttachment
            runs.append(
                Run(
                    text: (value.string as NSString).substring(with: range), bold: traits.contains(.traitBold),
                    italic: traits.contains(.traitItalic),
                    color: attributes[NSAttributedString.Key("PlenactColor")] as? String,
                    fontName: attributes[NSAttributedString.Key("PlenactFontName")] as? String,
                    imageFileName: photo?.fileName, imageWidth: photo?.fraction, imageAlignment: photo?.alignment,
                    fontSize: attributes[NSAttributedString.Key("PlenactFontSize")] as? Double,
                    destination: DescriptionLink.valid(attributes[DescriptionLink.key] as? String)))
        }

        guard
        runs.contains(where:
            {
                $0.destination != nil || $0.imageFileName != nil || $0.bold || $0.italic || $0.color != nil || $0.fontName != nil || $0.fontSize != nil
            }
        )
        else
        {
            return value.string
        }

        let encoder = JSONEncoder();    /* JSON encoding configuration */

        encoder.outputFormatting = .sortedKeys

        guard let data = try? encoder.encode(runs) else
        {
            return value.string
        }

        return prefix + data.base64EncodedString()
    }


    ///
    /// @fcn        PlanRichText.display(_:)
    /// @brief      Build SwiftUI attributed text from persisted rich-text runs
    /// @details    Applies supported family, size, bold, italic, and named colors, with plain-text
    ///             fallback when no runs decode
    ///
    /// @param[in]  value  Stored or user-entered text to decode, inspect, or display
    ///
    /// @return     (AttributedString) SwiftUI attributed text with the supported persisted run
    ///             styling
    ///
    static func display(_ value: String) -> AttributedString
    {
        var result = AttributedString(plain(value))     /* Accumulated output value */

        if let runs = runs(value)
        {
            result = AttributedString()

            for run in runs
            {
                var part       = AttributedString(run.imageFileName == nil ? run.text : "[Image]")             /* Current parsed content part */
                let family     =                                        /* Family operation value      */
                    run.fontName == "System" ? nil : run.fontName
                var font: Font =                                        /* Resolved text font          */
                family.map
                {
                    .custom($0, size: run.fontSize ?? 17)
                }

                ?? run.fontSize.map
                {
                    .system(size: $0)
                }
                ?? .body

                if run.bold
                {
                    font = font.bold()
                }

                if run.italic
                {
                    font = font.italic()
                }

                part.font = font

                if let name = run.color, let color = colors.first(where:
                    {
                        $0.0 == name
                    })?.1
                {
                    part.foregroundColor = Color(uiColor: color)
                }

                if let link = DescriptionLink.valid(run.destination) {
                    part.link = URL(string: link)
                }
                result.append(part)
            }
        }

        return result
    }
}


///
/// Bridges rich-text editing into SwiftUI
///
/// @section    Purpose
///     Binds the stored text representation to a native text view with configurable focus,
///     placeholder, and minimum height
///
struct RichTextEditor: UIViewRepresentable
{
    let placeholder:   String                   /* Empty-field guidance  */
    @Binding var text: String                   /* Text being processed  */
    var focus:         Binding<Bool>? = nil     /* Today Focus selection */
    var minimumHeight: CGFloat        = 80      /* Minimum height        */
    var verticalInset: CGFloat        = 6       /* Vertical inset        */
    var onPasteImages: (([UIImage], NSAttributedString, NSRange) -> NSAttributedString?)? = nil
    var onCommitEdit: (() -> Void)? = nil
    var onLink: ((DescriptionLink) -> Void)? = nil


    ///
    /// @fcn        RichTextEditor.makeCoordinator
    /// @brief      Create the native bridge coordinator
    /// @details    Creates the coordinator retained by SwiftUI for RichTextEditor so its delegate
    ///             or observation state can span view updates
    ///
    /// @return     (Coordinator) retained native bridge coordinator
    ///
    func makeCoordinator() -> Coordinator
    {
        Coordinator(self)
    }


    ///
    /// @fcn        RichTextEditor.makeUIView(context:)
    /// @brief      Create the native rich-text editor and keyboard controls
    /// @details    Configures dynamic type, the placeholder, delegate, supported formatting
    ///             toolbar, and initial attributed content
    ///
    /// @param[in]  context  Framework-supplied update context and coordinator access
    ///
    /// @return     (UITextView) native rich-text view configured with its delegate, placeholder,
    ///             and formatting accessory
    ///
    func makeUIView(context: Context) -> UITextView
    {
        let view = PlanRichTextView()         /* View being rendered */

        if onPasteImages != nil
        {
            view.pasteImages = { [weak coordinator = context.coordinator] images, body, range in
                coordinator?.parent.onPasteImages?(images, body, range)
            }
        }
        if onPasteImages != nil || onLink != nil { view.enableWritingTaps() }
        view.autocapitalizationType = .sentences
        view.backgroundColor = .clear
        view.isScrollEnabled = false
        view.adjustsFontForContentSizeCategory = true
        view.textContainerInset = UIEdgeInsets(top: verticalInset, left: 0, bottom: verticalInset, right: 0)
        view.textContainer.lineFragmentPadding = 0
        view.attributedText = PlanRichText.attributed(text)
        view.typingAttributes = [.font: UIFont.preferredFont(forTextStyle: .body), .foregroundColor: UIColor.label]
        view.accessibilityLabel = placeholder
        view.delegate = context.coordinator
        context.coordinator.view = view

        let hint = UILabel()    /* Hint operation value */

        hint.text = placeholder
        hint.font = .preferredFont(forTextStyle: .body)
        hint.textColor = .placeholderText
        hint.translatesAutoresizingMaskIntoConstraints = false

        view.addSubview(hint)
        NSLayoutConstraint.activate([
                hint.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                hint.topAnchor.constraint(equalTo: view.topAnchor, constant: verticalInset)
            ])

        context.coordinator.hint = hint
        hint.isHidden = !PlanRichText.plain(text).isEmpty

        let coordinator = context.coordinator           /* Native view lifecycle bridge */

        view.inputAccessoryView = PlenactKeyboardToolbar(
            input: view,
            formatting: KeyboardFormatting(
                toggle:
                {
                    [weak coordinator] in
                    coordinator?.toggle($0)
                },
                color:
                {
                    [weak coordinator] in
                    coordinator?.color($0)
                },
                font:
                {
                    [weak coordinator] name, size in
                    coordinator?.font(name: name, size: size)
                }
            ))

        return view
    }


    ///
    /// @fcn        RichTextEditor.updateUIView(_:context:)
    /// @brief      Synchronize retained rich-text content without losing selection
    /// @details    Refreshes the coordinator's parent, replaces only changed attributed content,
    ///             clamps the insertion position, and defers UIKit focus reconciliation until after
    ///             the SwiftUI update
    ///
    /// @param[in]  view     Native view inspected or synchronized by the operation
    /// @param[in]  context  Framework-supplied update context and coordinator access
    ///
    /// @return     (Void) no return value
    ///
    func updateUIView(_ view: UITextView, context: Context)
    {
        context.coordinator.parent = self
        if let native = view as? PlanRichTextView
        {
            native.pasteImages = onPasteImages == nil ? nil : { [weak coordinator = context.coordinator] images, body, range in
                coordinator?.parent.onPasteImages?(images, body, range)
            }
        }

        if PlanRichText.encode(view.attributedText) != text
        {
            let selection = view.selectedRange          /* Current selection state */

            view.attributedText = PlanRichText.attributed(text)
            view.selectedRange = NSRange(location: min(selection.location, view.textStorage.length), length: 0)
        }

        context.coordinator.hint?.isHidden = !PlanRichText.plain(text).isEmpty

        // UIKit focus changes must happen after SwiftUI finishes its current view update
        context.coordinator.scheduleFocusUpdate(view)
    }


    ///
    /// @fcn        RichTextEditor.sizeThatFits(_:uiView:context:)
    /// @brief      Measure the rich editor using its proposed width
    /// @details    Returns nil without a width proposal and otherwise fits native text height above
    ///             the configured minimum
    ///
    /// @param[in]  proposal  Parent layout proposal, including an optional available width
    /// @param[in]  uiView    Native editor whose fitting size is being measured
    /// @param[in]  context   Framework-supplied update context and coordinator access
    ///
    /// @return     (CGSize?) proposed width and fitted text height, or nil when the proposal has no
    ///             width
    ///
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize?
    {
        guard let width = proposal.width else
        {
            return nil
        }

        return CGSize(
            width: width,
            height: max(
                minimumHeight, uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height))
    }


    ///
    /// Synchronizes native rich-text changes and focus
    ///
    /// @section    Purpose
    ///     Retains current bindings, tracks the text view and placeholder weakly, and guards
    ///     deferred focus updates against re-entry
    ///
    class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate
    {
        var parent:    RichTextEditor                   /* Latest representable bindings */
        weak var view: UITextView?                      /* View being rendered           */
        weak var hint: UILabel?                         /* Hint operation value          */
        private var focusUpdatePending = false          /* Focus update pending          */
        private var applyingFocus      = false          /* Applying focus                */


        ///
        /// @fcn        RichTextEditor.Coordinator.init(_:)
        /// @brief      Retain the rich-text representable for native delegate callbacks
        /// @details    Stores the parent value that supplies the text and optional focus bindings;
        ///             later representable updates refresh that value
        ///
        /// @param[in]  parent  Representable value supplying the delegate's current bindings and
        ///                     callbacks
        ///
        /// @return     (Coordinator) initialized instance
        ///
        init(_ parent: RichTextEditor)
        {
            self.parent = parent
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.scheduleFocusUpdate(_:)
        /// @brief      Reconcile requested editor focus after the current view update
        /// @details    Coalesces main-queue work, rereads the latest binding, requires an attached
        ///             view, and suppresses delegate feedback during programmatic focus changes
        ///
        /// @param[in]  view  Native view inspected or synchronized by the operation
        ///
        /// @return     (Void) no return value
        ///
        func scheduleFocusUpdate(_ view: UITextView)
        {
            guard let focus = parent.focus, focus.wrappedValue != view.isFirstResponder,
            !focusUpdatePending
            else
            {
                return
            }

            focusUpdatePending = true

            DispatchQueue.main.async
            {
                [weak self, weak view] in
                guard let self else
                {
                    return
                }

                self.focusUpdatePending = false

                guard let view, view.window != nil, let focus = self.parent.focus,
                focus.wrappedValue != view.isFirstResponder
                else
                {
                    return
                }

                // Read the latest request: a user may have tapped another field while this was queued
                self.applyingFocus = true

                defer
                {
                    self.applyingFocus = false
                }

                if focus.wrappedValue
                {
                    view.becomeFirstResponder()
                }
                else
                {
                    view.resignFirstResponder()
                }
            }
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.textView(_:editMenuForTextIn:suggestedActions:)
        /// @brief      Resolve text view for Coordinator
        /// @details    Sets `onLink`, `selection` and `link` before returning
        ///
        /// @param[in]  textView          Text view (UITextView)
        /// @param[in]  range             Range (NSRange)
        /// @param[in]  suggestedActions  Suggested actions ([UIMenuElement])
        ///
        /// @return     (UIMenu?) text view when available
        ///
        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard let onLink = parent.onLink,
                  let selection = DescriptionLink(body: textView.attributedText, range: range)
            else { return nil }
            let link = UIAction(title: selection.destination == nil ? "Link…" : "Edit link…",
                                image: UIImage(systemName: "link")) { _ in onLink(selection) }
            return UIMenu(children: [link] + suggestedActions)
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.textViewDidChangeSelection(_:)
        /// @brief      Handle text view did change selection for Coordinator
        /// @details    Uses `textView.textStorage.attribute`, `attributes.removeValue` and
        ///             `NSAttributedString.Key`
        ///
        /// @param[in]  textView  Text view (UITextView)
        ///
        /// @return     (Void) No return value
        ///
        func textViewDidChangeSelection(_ textView: UITextView) {
            guard parent.onLink != nil, textView.selectedRange.length == 0,
                  textView.typingAttributes[DescriptionLink.key] != nil else { return }
            let cursor = textView.selectedRange.location
            if cursor > 0, cursor < textView.textStorage.length,
               let left = textView.textStorage.attribute(DescriptionLink.key, at: cursor - 1, effectiveRange: nil) as? String,
               left == textView.textStorage.attribute(DescriptionLink.key, at: cursor, effectiveRange: nil) as? String { return }
            var attributes = textView.typingAttributes
            attributes.removeValue(forKey: DescriptionLink.key)
            attributes.removeValue(forKey: .underlineStyle)
            let color = attributes[NSAttributedString.Key("PlenactColor")] as? String
            attributes[.foregroundColor] = PlanRichText.colors.first { $0.0 == color }?.1 ?? UIColor.label
            textView.typingAttributes = attributes
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.textViewDidChange(_:)
        /// @brief      Publish native rich-text edits back to the binding
        /// @details    Encodes supported formatting, updates placeholder visibility, and refreshes
        ///             the shared keyboard controls
        ///
        /// @param[in]  textView  Native rich-text editor delivering the delegate callback
        ///
        /// @return     (Void) no return value
        ///
        func textViewDidChange(_ textView: UITextView)
        {
            parent.text = PlanRichText.encode(textView.attributedText)
            if textView.undoManager?.isUndoing == true || textView.undoManager?.isRedoing == true
            {
                parent.onCommitEdit?()
            }
            hint?.isHidden = !textView.text.isEmpty

            PlenactKeyboard.shared.refreshActive()
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.textViewDidBeginEditing(_:)
        /// @brief      Reflect user-driven rich-editor focus in SwiftUI
        /// @details    Sets the parent focus binding only when the change was not initiated by the
        ///             coordinator's focus reconciliation
        ///
        /// @param[in]  textView  Native rich-text editor delivering the delegate callback
        ///
        /// @return     (Void) no return value
        ///
        func textViewDidBeginEditing(_ textView: UITextView)
        {
            if !applyingFocus, parent.focus?.wrappedValue == false
            {
                parent.focus?.wrappedValue = true
            }
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.textViewDidEndEditing(_:)
        /// @brief      Reflect user-driven rich-editor blur in SwiftUI
        /// @details    Clears the parent focus binding while avoiding a feedback loop from
        ///             programmatic focus changes
        ///
        /// @param[in]  textView  Native rich-text editor delivering the delegate callback
        ///
        /// @return     (Void) no return value
        ///
        func textViewDidEndEditing(_ textView: UITextView)
        {
            if !applyingFocus, parent.focus?.wrappedValue == true
            {
                parent.focus?.wrappedValue = false
            }
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.restore(_:selection:typing:)
        /// @brief      Restore attributed text, selection, and typing attributes
        /// @details    Registers the inverse state with Undo, clamps the restored selection to
        ///             valid bounds, and republishes the resulting text change
        ///
        /// @param[in]  text       Attributed or plain text to restore or display
        /// @param[in]  selection  Text selection or resolved navigation selection to retain
        /// @param[in]  typing     Typing attributes to restore with the text and selection
        ///
        /// @return     (Void) no return value
        ///
        func restore(_ text: NSAttributedString, selection: NSRange, typing: [NSAttributedString.Key: Any])
        {
            guard let view else
            {
                return
            }

            let previous     =                                                  /* Previous value for comparison */
                NSAttributedString(attributedString: view.attributedText)
            let oldSelection = view.selectedRange                               /* Old selection                 */
            let oldTyping    = view.typingAttributes                            /* Old typing                    */

            view.undoManager?.registerUndo(withTarget: self)
            {
                $0.restore(previous, selection: oldSelection, typing: oldTyping)
            }

            view.attributedText = text
            view.selectedRange = NSRange(
                location: min(selection.location, text.length),
                length: min(selection.length, max(0, text.length - selection.location)))
            view.typingAttributes = typing

            textViewDidChange(view)
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.apply(_:)
        /// @brief      Apply a formatting transform with Undo support
        /// @details    Registers the previous content and selection, transforms typing attributes
        ///             for an insertion point, or rewrites selected attributed runs while
        ///             preserving selection
        ///
        /// @param[in]  change  Transform from the current attributed-text attributes to their
        ///                     edited values
        ///
        /// @return     (Void) no return value
        ///
        func apply(_ change: ([NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any])
        {
            guard let view else
            {
                return
            }

            let previous  =                                                     /* Previous value for comparison */
                NSAttributedString(attributedString: view.attributedText)
            let selection = view.selectedRange                                  /* Current selection state       */
            let typing    = view.typingAttributes                               /* Active text-entry state       */

            view.undoManager?.registerUndo(withTarget: self)
            {
                $0.restore(previous, selection: selection, typing: typing)
            }

            if selection.length == 0
            {
                view.typingAttributes = change(view.typingAttributes);

                return
            }

            let copy =                                                                  /* Independent working copy */
                NSMutableAttributedString(attributedString: view.attributedText)

            copy.enumerateAttributes(in: selection)
            {
                attributes, range, _ in
                copy.setAttributes(change(attributes), range: range)
            }

            view.attributedText = copy
            view.selectedRange = selection

            textViewDidChange(view)
            parent.onCommitEdit?()
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.toggle(_:)
        /// @brief      Toggle one font trait for the current editing context
        /// @details    Derives the requested trait state from the caret or selection and applies it
        ///             through the shared undoable attribute transform
        ///
        /// @param[in]  trait  UIFont symbolic trait to toggle in the current selection or typing
        ///                    attributes
        ///
        /// @return     (Void) no return value
        ///
        func toggle(_ trait: UIFontDescriptor.SymbolicTraits)
        {
            guard let view else
            {
                return
            }

            let attributes =                    /* Attributed-text settings */
            view.selectedRange.length == 0
            ? view.typingAttributes
            : view.textStorage.attributes(at: view.selectedRange.location, effectiveRange: nil)
            let enabled =                                                                       /* Feature availability flag */
                !((attributes[.font] as? UIFont)?.fontDescriptor.symbolicTraits.contains(trait) ?? false)

            apply
            {
                attributes in

                var attributes = attributes                                                     /* Attributed-text settings */
                let font       =                                                                /* Resolved text font       */
                    (attributes[.font] as? UIFont) ?? .preferredFont(forTextStyle: .body)
                var traits     = font.fontDescriptor.symbolicTraits                             /* Native display traits    */

                if enabled
                {
                    traits.insert(trait)
                }
                else
                {
                    traits.remove(trait)
                }

                attributes[.font] = UIFont(
                    descriptor: font.fontDescriptor.withSymbolicTraits(traits) ?? font.fontDescriptor,
                    size: font.pointSize)

                return attributes
            }
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.font(name:size:)
        /// @brief      Apply a font family or size without discarding traits
        /// @details    Keeps existing symbolic traits and unspecified settings while retaining
        ///             Plenact font metadata for persistence
        ///
        /// @param[in]  name  Requested font family; nil retains the current family
        /// @param[in]  size  Requested font size; nil retains the current size
        ///
        /// @return     (Void) no return value
        ///
        func font(name: String?, size: Double?)
        {
            apply
            {
                attributes in

                var attributes = attributes                                                     /* Attributed-text settings */
                let old        =                                                                /* Previous operation state */
                    (attributes[.font] as? UIFont) ?? .preferredFont(forTextStyle: .body)
                let pointSize  = size.map                                                       /* Point size               */
                {
                    CGFloat($0)
                }
                ?? old.pointSize
                let base =              /* Base value before overrides */
                name == "System"
                ? UIFont.systemFont(ofSize: pointSize)
                : (name.flatMap
                    {
                        UIFont(name: $0, size: pointSize)
                    }
                    ?? old.withSize(pointSize))

                attributes[.font] = UIFont(
                    descriptor: base.fontDescriptor.withSymbolicTraits(old.fontDescriptor.symbolicTraits)
                    ?? base.fontDescriptor, size: pointSize)

                if let name
                {
                    attributes[NSAttributedString.Key("PlenactFontName")] = name
                }

                if let size
                {
                    attributes[NSAttributedString.Key("PlenactFontSize")] = size
                }

                return attributes
            }
        }


        ///
        /// @fcn        RichTextEditor.Coordinator.color(_:)
        /// @brief      Apply a named rich-text foreground color
        /// @details    Uses the shared color catalog and removes explicit stored color metadata
        ///             when the Default color is selected
        ///
        /// @param[in]  name  Named rich-text color; Default clears the explicit color override
        ///
        /// @return     (Void) no return value
        ///
        func color(_ name: String)
        {
            apply
            {
                attributes in

                var attributes = attributes     /* Attributed-text settings */

                attributes[.foregroundColor] = PlanRichText.colors.first(where:
                    {
                        $0.0 == name
                    })?.1 ?? UIColor.label
                attributes[NSAttributedString.Key("PlenactColor")] = name == "Default" ? nil : name

                return attributes
            }
        }
    }
}


///
/// Plan inline image attachment
///
/// @section    Purpose
///     A stable body reference to media owned by a Card or Note
///
final class PlanInlineImageAttachment: NSTextAttachment
{
    let fileName: String
    let fraction: Double?
    let alignment: String?

    ///
    /// @fcn        PlanInlineImageAttachment.richValue
    /// @brief      Resolve rich value for PlanInlineImageAttachment
    /// @details    Uses `value.addAttribute`
    ///
    /// @return     (NSAttributedString) rich value
    ///
    var richValue: NSAttributedString
    {
        let value = NSMutableAttributedString(attachment: self)
        if let alignment
        {
            let style = NSMutableParagraphStyle()
            style.alignment = alignment == "right" ? .right : alignment == "center" ? .center : .left
            value.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: 1))
        }
        return value
    }

    ///
    /// @fcn        PlanInlineImageAttachment.init(fileName:fraction:alignment:)
    /// @brief      Load an owned inline image by safe filename, using a placeholder when the
    ///             original is unavailable
    /// @details    Sets `fileName`, `fraction` and `alignment` during construction
    ///
    /// @param[in]  fileName   Owned image filename without directory components
    /// @param[in]  fraction   Fraction (Double?)
    /// @param[in]  alignment  Alignment (String?)
    ///
    /// @return     (PlanInlineImageAttachment) Initialized PlanInlineImageAttachment
    ///
    init(fileName: String, fraction: Double? = nil, alignment: String? = nil)
    {
        self.fileName = fileName
        self.fraction = fraction.map { min(1, max(0.1, $0)) }
        self.alignment = alignment
        super.init(data: nil, ofType: nil)
        if fileName == (fileName as NSString).lastPathComponent, fileName != ".", fileName != "..",
           let url = CardAttachmentStore.fileURL(for: KanbanAttachment(fileName: fileName))
        {
            image = UIImage(contentsOfFile: url.path)
        }
        if image == nil { image = UIImage(systemName: "photo") }
        fit(width: 280)
    }


    ///
    /// @fcn        PlanInlineImageAttachment.init(coder:)
    /// @brief      Decode the retained image filename and inherited text-attachment state
    /// @details    Uses `coder.decodeObject`, `coder.containsValue` and `coder.decodeDouble`
    ///
    /// @param[in]  coder  Archive coder retaining image-attachment state
    ///
    /// @return     (PlanInlineImageAttachment?) Initialized PlanInlineImageAttachment
    ///
    required init?(coder: NSCoder)
    {
        fileName = coder.decodeObject(forKey: "PlenactImageFileName") as? String ?? ""
        fraction = coder.containsValue(forKey: "widthFraction") ? coder.decodeDouble(forKey: "widthFraction") : nil
        alignment = coder.containsValue(forKey: "alignment") ? coder.decodeObject(of: NSString.self, forKey: "alignment") as String? : nil
        super.init(coder: coder)
    }


    ///
    /// @fcn        PlanInlineImageAttachment.encode(with:)
    /// @brief      Archive the original image filename alongside the inherited text-attachment data
    /// @details    Uses `super.encode` and `coder.encode`
    ///
    /// @param[in]  coder  Archive coder retaining image-attachment state
    ///
    /// @return     (Void) No return value
    ///
    override func encode(with coder: NSCoder)
    {
        super.encode(with: coder)
        coder.encode(fileName, forKey: "PlenactImageFileName")
        if let fraction { coder.encode(fraction, forKey: "widthFraction") }
        if let alignment { coder.encode(alignment, forKey: "alignment") }
    }


    ///
    /// @fcn        PlanInlineImageAttachment.fit(width:)
    /// @brief      Fit the inline image to the available width while preserving its aspect ratio
    /// @details    Uses `fraction.map`
    ///
    /// @param[in]  width  Available image width in points
    ///
    /// @return     (Void) No return value
    ///
    func fit(width: CGFloat)
    {
        guard let image, image.size.width > 0 else { return }
        let width = fraction.map { max(1, width * $0) } ?? min(max(1, width), image.size.width)
        bounds = CGRect(x: 0, y: 0, width: width, height: width * image.size.height / image.size.width)
    }
}


///
/// Plan rich text view
///
/// @section    Purpose
///     Uses the system Paste command; clipboard bytes are read only after the user requests Paste
///
final class PlanRichTextView: UITextView
{
    private var pendingPhoto: (body: String, selection: NSRange)?
    var imagePasteboard: UIPasteboard = .general
    var pasteImages: (([UIImage], NSAttributedString, NSRange) -> NSAttributedString?)?

    ///
    /// @fcn        PlanRichTextView.canPerformAction(_:withSender:)
    /// @brief      Offer image Paste for an editable image-capable editor, deferring other actions
    ///             to UIKit
    /// @details    Uses `imagePasteboard.hasImages` and `super.canPerformAction`
    ///
    /// @param[in]  action  Action attributed to the event or requested by UIKit
    /// @param[in]  sender  UIKit action sender, when supplied
    ///
    /// @return     (Bool) True when UIKit or the image-paste capability can perform this action
    ///
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool
    {
        if action == #selector(paste(_:)), pasteImages != nil, isEditable, imagePasteboard.hasImages
        { return true }
        return super.canPerformAction(action, withSender: sender)
    }


    ///
    /// @fcn        PlanRichTextView.paste(_:)
    /// @brief      Insert clipboard images through the checked callback and keep text unchanged on
    ///             rejection
    /// @details    Uses `super.paste` and `imagePasteboard.image.map`
    ///
    /// @param[in]  sender  UIKit action sender, when supplied
    ///
    /// @return     (Void) No return value
    ///
    override func paste(_ sender: Any?)
    {
        guard isEditable, pasteImages != nil, imagePasteboard.hasImages else
        {
            super.paste(sender)
            return
        }
        insertPhotos(imagePasteboard.images ?? imagePasteboard.image.map { [$0] } ?? [])
    }


    ///
    /// @fcn        PlanRichTextView.insertPhotos(_:)
    /// @brief      Insert photos for PlanRichTextView
    /// @details    Uses `undoManager?.setActionName`
    ///
    /// @param[in]  images  Images ([UIImage])
    ///
    /// @return     (Void) No return value
    ///
    func insertPhotos(_ images: [UIImage])
    {
        guard isEditable, let pasteImages, !images.isEmpty else { return }
        let previous = NSAttributedString(attributedString: attributedText)
        let selection = selectedRange
        guard let inserted = pasteImages(images, previous, selection) else { return }
        let position = selection.location + inserted.length - (previous.length - selection.length)
        replaceBody(inserted, selection: NSRange(location: position, length: 0))
        undoManager?.setActionName("Paste image")
    }


    ///
    /// @fcn        PlanRichTextView.replaceBody(_:selection:)
    /// @brief      Replace attributed content and selection while registering the previous body for
    ///             Undo
    /// @details    Uses `undoManager?.registerUndo`, `target.replaceBody` and
    ///             `textStorage.setAttributedString`
    ///
    /// @param[in]  value      Replacement attributed body
    /// @param[in]  selection  Cursor or selection range to restore with the replacement body
    ///
    /// @return     (Void) No return value
    ///
    private func replaceBody(_ value: NSAttributedString, selection: NSRange)
    {
        let old = NSAttributedString(attributedString: attributedText)
        let oldSelection = selectedRange
        undoManager?.registerUndo(withTarget: self) { target in
            target.replaceBody(old, selection: oldSelection)
        }
        textStorage.setAttributedString(value)
        selectedRange = selection
        var attributes = typingAttributes
        attributes.removeValue(forKey: .attachment)
        attributes.removeValue(forKey: .paragraphStyle)
        typingAttributes = attributes
        delegate?.textViewDidChange?(self)
        invalidateIntrinsicContentSize()
    }


    ///
    /// @fcn        PlanRichTextView.layoutSubviews
    /// @brief      Resize owned inline image attachments to the current text-container width
    /// @details    Requires `width > 1` before continuing
    ///
    /// @return     (Void) No return value
    ///
    override func layoutSubviews()
    {
        super.layoutSubviews()
        let width = bounds.width - textContainerInset.left - textContainerInset.right
            - textContainer.lineFragmentPadding * 2
        guard width > 1 else { return }
        var changed = false
        textStorage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: textStorage.length))
        {
            value, _, _ in
            guard let image = value as? PlanInlineImageAttachment else { return }
            let previous = image.bounds
            image.fit(width: width)
            changed = changed || image.bounds != previous
        }
        if changed
        {
            layoutManager.invalidateLayout(forCharacterRange: NSRange(location: 0, length: textStorage.length), actualCharacterRange: nil)
            invalidateIntrinsicContentSize()
        }
    }
}


extension PlanRichTextView: PHPickerViewControllerDelegate
{
    ///
    /// @fcn        PlanRichTextView.photoPresenter
    /// @brief      Resolve photo presenter for PlanRichTextView
    /// @details    Uses `presenter?.presentedViewController`
    ///
    /// @return     (UIViewController?) photo presenter when available
    ///
    private var photoPresenter: UIViewController?
    {
        var presenter = window?.rootViewController
        while let next = presenter?.presentedViewController { presenter = next }
        guard let presenter, presenter.viewIfLoaded?.window === window, !presenter.isBeingDismissed,
              isDescendant(of: presenter.view) else { return nil }
        return presenter
    }

    ///
    /// @fcn        PlanRichTextView.chooseInlinePhoto
    /// @brief      Choose inline photo
    /// @details    Uses `PlanRichText.encode` and `presenter.present`
    ///
    /// @return     (Void) No return value
    ///
    func chooseInlinePhoto()
    {
        guard isEditable, pasteImages != nil, let presenter = photoPresenter else { return }
        pendingPhoto = (PlanRichText.encode(attributedText), selectedRange)
        var configuration = PHPickerConfiguration()
        configuration.filter = .images
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = self
        presenter.present(picker, animated: true)
    }


    ///
    /// @fcn        PlanRichTextView.picker(_:didFinishPicking:)
    /// @brief      Handle picker for PlanRichTextView
    /// @details    Uses `picker.dismiss`, `provider.loadObject` and `PlanRichText.encode`
    ///
    /// @param[in]  picker   Picker (PHPickerViewController)
    /// @param[in]  results  Results ([PHPickerResult])
    ///
    /// @return     (Void) No return value
    ///
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult])
    {
        let target = pendingPhoto
        pendingPhoto = nil
        guard let target, let provider = results.first?.itemProvider else
        {
            picker.dismiss(animated: true)
            return
        }
        provider.loadObject(ofClass: UIImage.self) { [weak self, weak picker] object, _ in
            let image = object as? UIImage
            DispatchQueue.main.async {
                guard let picker, picker.presentingViewController != nil else { return }
                picker.dismiss(animated: true) {
                    guard let self, self.window != nil, self.pasteImages != nil else { return }
                    guard let image, PlanRichText.encode(self.attributedText) == target.body else
                    {
                        let alert = UIAlertController(title: "Couldn’t insert photo",
                            message: "Your text is unchanged. Choose the photo again.", preferredStyle: .alert)
                        alert.addAction(UIAlertAction(title: "OK", style: .default))
                        self.photoPresenter?.present(alert, animated: true)
                        return
                    }
                    self.selectedRange = target.selection
                    self.insertPhotos([image])
                }
            }
        }
    }


    ///
    /// @fcn        PlanRichTextView.enableWritingTaps
    /// @brief      Handle enable writing taps for PlanRichTextView
    /// @details    Sets `tap`, `tap.cancelsTouchesInView` and `tap.delegate` before returning
    ///
    /// @return     (Void) No return value
    ///
    func enableWritingTaps()
    {
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleWritingTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = delegate as? RichTextEditor.Coordinator
        addGestureRecognizer(tap)
    }


    ///
    /// @fcn        PlanRichTextView.characterIndex(at:)
    /// @brief      Resolve character index for PlanRichTextView
    /// @details    Requires `textStorage.length > 0` before continuing
    ///
    /// @param[in]  point  Point (CGPoint)
    ///
    /// @return     (Int?) character index when available
    ///
    func characterIndex(at point: CGPoint) -> Int?
    {
        guard textStorage.length > 0 else { return nil }
        let position = CGPoint(x: point.x - textContainerInset.left, y: point.y - textContainerInset.top)
        let glyph = layoutManager.glyphIndex(for: position, in: textContainer)
        guard glyph < layoutManager.numberOfGlyphs else { return nil }
        let index = layoutManager.characterIndexForGlyph(at: glyph)
        guard index < textStorage.length,
              layoutManager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1),
                                         in: textContainer).contains(position) else { return nil }
        return index
    }


    ///
    /// @fcn        PlanRichTextView.photoIndex(at:)
    /// @brief      Resolve photo index for PlanRichTextView
    /// @details    Uses `textStorage.attribute`
    ///
    /// @param[in]  point  Point (CGPoint)
    ///
    /// @return     (Int?) photo index when available
    ///
    func photoIndex(at point: CGPoint) -> Int? {
        guard pasteImages != nil, let index = characterIndex(at: point),
              textStorage.attribute(.attachment, at: index, effectiveRange: nil) is PlanInlineImageAttachment
        else { return nil }
        return index
    }


    ///
    /// @fcn        PlanRichTextView.handleWritingTap(_:)
    /// @brief      Handle writing tap
    /// @details    Requires `isEditable, isUserInteractionEnabled` before continuing
    ///
    /// @param[in]  tap  Tap (UITapGestureRecognizer)
    ///
    /// @return     (Void) No return value
    ///
    @objc private func handleWritingTap(_ tap: UITapGestureRecognizer)
    {
        guard isEditable, isUserInteractionEnabled else { return }
        let point = tap.location(in: self)
        if let onLink = (delegate as? RichTextEditor.Coordinator)?.parent.onLink,
           let index = characterIndex(at: point),
           let link = DescriptionLink.at(index, in: attributedText) {
            onLink(link)
            return
        }
        if let index = photoIndex(at: point)
        {
            editPhoto(at: index)
            return
        }
        // Let UIKit handle selection when already writing. On the first tap the
        // surrounding SwiftUI scroll view can leave the editor without focus.
        guard !isFirstResponder, becomeFirstResponder() else { return }
        if let position = closestPosition(to: point)
        {
            selectedTextRange = textRange(from: position, to: position)
        }
    }


    ///
    /// @fcn        PlanRichTextView.editPhoto(at:)
    /// @brief      Handle edit photo for PlanRichTextView
    /// @details    Uses `textStorage.attribute`, `PlanRichText.encode` and `presenter.present`
    ///
    /// @param[in]  index  Position in the collection
    ///
    /// @return     (Void) No return value
    ///
    func editPhoto(at index: Int)
    {
        guard index >= 0, index < textStorage.length, let presenter = photoPresenter,
              let photo = textStorage.attribute(.attachment, at: index, effectiveRange: nil)
                as? PlanInlineImageAttachment, let image = photo.image else { return }
        let original = PlanRichText.encode(attributedText)
        let panel = InlinePhotoPanel(image: image, fraction: photo.fraction, alignment: photo.alignment)
        { [weak self] width, alignment, remove in
            guard let self, PlanRichText.encode(self.attributedText) == original else { return }
            self.updatePhoto(at: index, fraction: width, alignment: alignment, remove: remove)
        }
        presenter.present(UIHostingController(rootView: panel), animated: true)
    }


    ///
    /// @fcn        PlanRichTextView.updatePhoto(at:fraction:alignment:remove:)
    /// @brief      Update photo for PlanRichTextView
    /// @details    Requires `fraction != old.fraction || alignment != old.alignment` before
    ///             continuing
    ///
    /// @param[in]  index      Position in the collection
    /// @param[in]  fraction   Fraction (Double?)
    /// @param[in]  alignment  Alignment (String?)
    /// @param[in]  remove     Remove (Bool)
    ///
    /// @return     (Void) No return value
    ///
    func updatePhoto(at index: Int, fraction: Double?, alignment: String?, remove: Bool = false)
    {
        guard isEditable, pasteImages != nil, index >= 0, index < textStorage.length,
              let old = textStorage.attribute(.attachment, at: index, effectiveRange: nil)
                as? PlanInlineImageAttachment else { return }
        let body = NSMutableAttributedString(attributedString: attributedText)
        let replacement = NSMutableAttributedString(string: "")
        if !remove
        {
            guard fraction != old.fraction || alignment != old.alignment else { return }
            let text = body.string as NSString
            let newline = NSAttributedString(string: "\n", attributes: [.font: UIFont.preferredFont(forTextStyle: .body)])
            if alignment != nil, index > 0, text.character(at: index - 1) != 10 { replacement.append(newline) }
            let updated = PlanInlineImageAttachment(fileName: old.fileName, fraction: fraction, alignment: alignment)
            replacement.append(updated.richValue)
            if alignment != nil, index + 1 < text.length, text.character(at: index + 1) != 10 { replacement.append(newline) }
        }
        body.replaceCharacters(in: NSRange(location: index, length: 1), with: replacement)
        replaceBody(body, selection: NSRange(location: index + replacement.length, length: 0))
        undoManager?.setActionName(remove ? "Remove inline photo" : "Format photo")
        (delegate as? RichTextEditor.Coordinator)?.parent.onCommitEdit?()
    }
}

///
/// Inline photo panel
///
/// @section    Purpose
///     Present photos within the current content
///
private struct InlinePhotoPanel: View
{
    let image: UIImage
    @State var fraction: Double?
    @State var alignment: String?
    let apply: (Double?, String?, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var fullScreen = false
    private let presets = [20, 35, 60, 85, 100]
    private let names = ["Thumbnail", "Small", "Medium", "Large", "Full width"]

    ///
    /// @fcn        InlinePhotoPanel.body
    /// @brief      Build the inline photo panel interface
    /// @details    Includes “View full photo”, “Photo size” and “Width” in the rendered content
    ///
    /// @return     (some View) inline photo panel content
    ///
    var body: some View
    {
        NavigationStack {
            Form {
                Section {
                    Button { fullScreen = true } label: {
                        GeometryReader { proxy in
                            Image(uiImage: image).resizable().scaledToFit()
                                .frame(width: proxy.size.width * (fraction ?? 1), height: proxy.size.height)
                                .frame(maxWidth: .infinity, alignment: alignment == "right" ? .trailing :
                                        alignment == "left" ? .leading : .center)
                        }.frame(height: 190)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .padding(10).background(.regularMaterial, in: Circle())
                        }
                    }.accessibilityLabel("View full photo")
                }
                Section("Photo size") {
                    Picker("Width", selection: $fraction) {
                        Text("Automatic").tag(nil as Double?)
                        ForEach(presets.indices, id: \.self) { i in
                            Text("\(names[i]) · \(presets[i])%").tag(Optional(Double(presets[i]) / 100))
                        }
                        if let fraction, !presets.contains(where: { Double($0) / 100 == fraction }) {
                            Text("Custom · \(Int((fraction * 100).rounded()))%").tag(Optional(fraction))
                        }
                    }
                    Slider(value: Binding(get: { fraction ?? 1 }, set: { fraction = ($0 * 100).rounded() / 100 }),
                           in: 0.1...1, step: 0.01)
                        .accessibilityLabel("Custom photo width")
                }
                Section {
                    Picker("Alignment", selection: $alignment) {
                        Text("Inline").tag(nil as String?)
                        ForEach(["left", "center", "right"], id: \.self) { side in
                            Text(side.capitalized).tag(Optional(side))
                        }
                    }.pickerStyle(.segmented)
                } header: { Text("Alignment") } footer: {
                    Text("Left, center and right place the photo on its own line.")
                }
                Section {
                    Button("Remove from text", role: .destructive) { apply(nil, nil, true); dismiss() }
                } footer: { Text("The photo stays in your attachments.") }
            }
            .navigationTitle("Photo in text").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { apply(fraction, alignment, false); dismiss() } }
            }
            .fullScreenCover(isPresented: $fullScreen) {
                ZStack(alignment: .topTrailing) {
                    Color.black.ignoresSafeArea()
                    Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                    Button("Done") { fullScreen = false }.buttonStyle(.borderedProminent).padding()
                }
            }
        }.tint(.teal)
    }
}

extension RichTextEditor.Coordinator
{
    ///
    /// @fcn        RichTextEditor.Coordinator.gestureRecognizer(_:shouldRecognizeSimultaneouslyWith:)
    /// @brief      Check the gesture recognizer condition for Coordinator
    /// @details    Evaluates `true`
    ///
    /// @param[in]  gestureRecognizer       Gesture recognizer (UIGestureRecognizer)
    /// @param[in]  otherGestureRecognizer  Other gesture recognizer (UIGestureRecognizer)
    ///
    /// @return     (Bool) Whether the condition holds
    ///
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool
    {
        true
    }
}


///
/// A short-lived UTF-16 selection. Reject a stale draft instead of linking different words.
///
/// @section    Purpose
///     Create and resolve item links embedded in descriptions
///
struct DescriptionLink: Identifiable
{
    static let key = NSAttributedString.Key("PlenactDescriptionLink")
    let id = UUID()
    let body: NSAttributedString
    let range: NSRange
    let destination: String?

    ///
    /// @fcn        DescriptionLink.label
    /// @brief      Resolve label for DescriptionLink
    /// @details    Returns `(body.string as NSString).substring(with: range)`
    ///
    /// @return     (String) label
    ///
    var label: String { (body.string as NSString).substring(with: range) }

    ///
    /// @fcn        DescriptionLink.item(_:_:)
    /// @brief      Resolve item for DescriptionLink
    /// @details    Builds a Plenact Card URL from the owner UUID and item identifier
    ///
    /// @param[in]  owner  Owner (UUID)
    /// @param[in]  id     Identifier of the target
    ///
    /// @return     (String) item
    ///
    static func item(_ owner: UUID, _ id: Int) -> String {
        "plenact-item://card/\(owner.uuidString)/\(id)"
    }


    ///
    /// @fcn        DescriptionLink.remap(_:from:to:ids:)
    /// @brief      Only rewrite links whose owner and target are both part of this copy
    /// @details    Uses `body.hasPrefix`, `body.dropFirst` and `JSONSerialization.jsonObject`
    ///
    /// @param[in]  body         Body (String?)
    /// @param[in]  source       Source (UUID)
    /// @param[in]  destination  Destination (UUID)
    /// @param[in]  ids          Ids ([Int: Int])
    ///
    /// @return     (String?) remap when available
    ///
    static func remap(_ body: String?, from source: UUID, to destination: UUID, ids: [Int: Int]) -> String? {
        guard let body, body.hasPrefix(PlanRichText.prefix),
              let data = Data(base64Encoded: String(body.dropFirst(PlanRichText.prefix.count))),
              var runs = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return body }
        var changed = false
        for index in runs.indices {
            guard let link = runs[index]["destination"] as? String,
                  let id = targetNumber(link), link == item(source, id), let replacement = ids[id] else { continue }
            runs[index]["destination"] = item(destination, replacement)
            changed = true
        }
        guard changed, let bytes = try? JSONSerialization.data(withJSONObject: runs, options: [.sortedKeys]) else { return body }
        return PlanRichText.prefix + bytes.base64EncodedString()
    }


    ///
    /// @fcn        DescriptionLink.targetNumber(_:)
    /// @brief      Resolve target number for DescriptionLink
    /// @details    Uses `value.split`
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (Int?) target number when available
    ///
    static func targetNumber(_ value: String) -> Int? {
        guard itemID(value) != nil, let number = value.split(separator: "/").last else { return nil }
        return Int(number)
    }


    ///
    /// @fcn        DescriptionLink.itemID(_:)
    /// @brief      Resolve item ID for DescriptionLink
    /// @details    Uses `value.split`
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (String?) item ID when available
    ///
    static func itemID(_ value: String) -> String? {
        let parts = value.split(separator: "/")
        guard parts.count == 4, let owner = UUID(uuidString: String(parts[2])),
              let id = Int(parts[3]), value == item(owner, id) else { return nil }
        return "\(owner):\(id)"
    }


    ///
    /// @fcn        DescriptionLink.valid(_:)
    /// @brief      Resolve valid for DescriptionLink
    /// @details    Uses `CardAttachmentStore.webURL`
    ///
    /// @param[in]  value  Input value
    ///
    /// @return     (String?) valid when available
    ///
    static func valid(_ value: String?) -> String? {
        guard let value else { return nil }
        if itemID(value) != nil { return value }
        return CardAttachmentStore.webURL(from: value)?.absoluteString
    }


    ///
    /// @fcn        DescriptionLink.init(body:range:)
    /// @brief      Initialize DescriptionLink
    /// @details    Sets `body` and `range` during construction
    ///
    /// @param[in]  body   Body (NSAttributedString)
    /// @param[in]  range  Range (NSRange)
    ///
    /// @return     (DescriptionLink?) Initialized instance or nil if initialization fails
    ///
    init?(body: NSAttributedString, range: NSRange) {
        guard range.length > 0, let slice = Range(range, in: body.string),
              !body.string[slice].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !body.string[slice].contains("\u{FFFC}") else { return nil }
        self.body = NSAttributedString(attributedString: body)
        self.range = range
        destination = body.attribute(Self.key, at: range.location, effectiveRange: nil) as? String
    }


    ///
    /// @fcn        DescriptionLink.at(_:in:)
    /// @brief      Resolve at for DescriptionLink
    /// @details    Uses `body.attribute`
    ///
    /// @param[in]  index  Position in the collection
    /// @param[in]  body   Body (NSAttributedString)
    ///
    /// @return     (Self?) at when available
    ///
    static func at(_ index: Int, in body: NSAttributedString) -> Self? {
        var range = NSRange()
        guard index >= 0, index < body.length,
              body.attribute(key, at: index, longestEffectiveRange: &range,
                             in: NSRange(location: 0, length: body.length)) != nil else { return nil }
        return Self(body: body, range: range)
    }


    ///
    /// @fcn        DescriptionLink.replacing(in:with:)
    /// @brief      Resolve replacing for DescriptionLink
    /// @details    Requires `PlanRichText.encode(PlanRichText.attributed(current)) ==
    ///             PlanRichText.encode(body)` before continuing
    ///
    /// @param[in]  current  Current (String)
    /// @param[in]  value    Input value
    ///
    /// @return     (String?) replacing when available
    ///
    func replacing(in current: String, with value: String?) -> String? {
        guard PlanRichText.encode(PlanRichText.attributed(current)) == PlanRichText.encode(body) else { return nil }
        let copy = NSMutableAttributedString(attributedString: body)
        if let value {
            guard let valid = Self.valid(value) else { return nil }
            copy.addAttribute(Self.key, value: valid, range: range)
        } else {
            copy.removeAttribute(Self.key, range: range)
            copy.removeAttribute(.underlineStyle, range: range)
            body.enumerateAttribute(NSAttributedString.Key("PlenactColor"), in: range) { name, span, _ in
                let color = PlanRichText.colors.first { $0.0 == name as? String }?.1 ?? UIColor.label
                copy.addAttribute(.foregroundColor, value: color, range: span)
            }
        }
        return PlanRichText.encode(copy)
    }
}
