// -------------------------------------------------------------------------------------------------
// @file       SourceInventory.swift
// @brief      Audit actual Swift Codable declarations and preference-key string segments
// @details    Supported User Data Model versions: 1.0 source mapping; Version 0 reference.
//             Build-time inventory only. Uses SwiftSyntax rather than parsing model bodies by regex
//
// -------------------------------------------------------------------------------------------------
import Foundation
import SwiftParser
import SwiftSyntax

///
/// Inventory
///
/// @section    Purpose
///     Traverses source syntax without executing app code or reading user data
///
final class Inventory: SyntaxVisitor
{
    var models: [[String: Any]] = []    /* Models lookup entries       */
    var keys: Set<String>       = []    /* Keys used by this operation */

    ///
    /// @fcn        Inventory.owner(_:)
    /// @brief      Qualify nested source types independently of similarly named store documents
    /// @details    Uses `current.as`, `names.insert` and `names.joined`
    ///
    /// @param[in]  node  Current declaration
    ///
    /// @return     (String) Qualified enclosing type path
    ///
    func owner(_ node: some SyntaxProtocol) -> String
    {
        var names: [String] = []                /* Names used by this operation */
        var parent          = node.parent       /* Owning view or model         */

        while let current = parent
        {
            if let value = current.as(StructDeclSyntax.self)
            {
                names.insert(value.name.text, at: 0)
            }
            else if let value = current.as(EnumDeclSyntax.self)
            {
                names.insert(value.name.text, at: 0)
            }

            parent = current.parent
        }
        return names.joined(separator: ".")
    }


    ///
    /// @fcn        Inventory.collect(name:parent:inheritance:members:)
    /// @brief      Record direct stored members of an explicitly Codable source declaration
    /// @details    Uses `inheritance?.inheritedTypes.map`, `protocols.contains` and
    ///             `member.decl.as`
    ///
    /// @param[in]  name         Declaration name
    /// @param[in]  parent       Qualified enclosing type
    /// @param[in]  inheritance  Explicit protocol inheritance
    /// @param[in]  members      Direct member declarations
    ///
    /// @return     (Void) Void; appends a source-inventory entry when applicable
    ///
    func collect(name: String, parent: String, inheritance: InheritanceClauseSyntax?, members: MemberBlockItemListSyntax)
    {
        let protocols =                                                                 /* Mapped protocols values */
            inheritance?.inheritedTypes.map { $0.type.trimmedDescription } ?? []

        guard protocols.contains(where: { ["Codable", "Encodable", "Decodable"].contains($0) }) else
        {
            return
        }

        var fields: [[String: String]] = []     /* Record fields under review */
        var cases: [String]            = []     /* Supported enum cases       */

        for member in members
        {
            if let declaration = member.decl.as(EnumCaseDeclSyntax.self)
            {
                cases.append(declaration.trimmedDescription)
            }
            guard let variable = member.decl.as(VariableDeclSyntax.self),
                  !variable.modifiers.contains(where: { ["static", "class"].contains($0.name.text) }) else
            {
                continue
            }
            for binding in variable.bindings
            {
                if let block = binding.accessorBlock
                {
                    switch block.accessors
                    {
                    case .getter:
                        continue
                    case .accessors(let accessors):
                        if accessors.contains(where: { !["didSet", "willSet"].contains($0.accessorSpecifier.text) })
                        {
                            continue
                        }
                    @unknown default:
                        fatalError("Unsupported Swift accessor syntax")
                    }
                }
                fields.append(["name": binding.pattern.trimmedDescription,
                               "declaration": binding.trimmedDescription])
            }
        }
        models.append(["name": parent.isEmpty ? name : parent + "." + name,
                       "fields": fields, "cases": cases])
    }


    ///
    /// @fcn        Inventory.visit(_:)
    /// @brief      Inspect Codable structs and continue into nested declarations
    /// @details    Uses `collect` and `owner`
    ///
    /// @param[in]  node  Struct declaration
    ///
    /// @return     (SyntaxVisitorContinueKind) Continue traversing children
    ///
    override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind
    {
        collect(name: node.name.text, parent: owner(node), inheritance: node.inheritanceClause, members: node.memberBlock.members)
        return .visitChildren
    }


    ///
    /// @fcn        Inventory.visit(_:)
    /// @brief      Inspect Codable enums and continue into nested declarations
    /// @details    Uses `collect` and `owner`
    ///
    /// @param[in]  node  Enum declaration
    ///
    /// @return     (SyntaxVisitorContinueKind) Continue traversing children
    ///
    override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind
    {
        collect(name: node.name.text, parent: owner(node), inheritance: node.inheritanceClause, members: node.memberBlock.members)
        return .visitChildren
    }


    ///
    /// @fcn        Inventory.visit(_:)
    /// @brief      Record Plenact literal key segments while excluding comments and interpolation
    ///             code
    /// @details    Uses `value.hasPrefix` and `keys.insert`
    ///
    /// @param[in]  node  String segment
    ///
    /// @return     (SyntaxVisitorContinueKind) Continue traversing children
    ///
    override func visit(_ node: StringSegmentSyntax) -> SyntaxVisitorContinueKind
    {
        let value = node.content.text           /* Value being processed */

        if value.hasPrefix("Plenact.") || value.hasPrefix("plenact.creationDraft.")
        {
            keys.insert(value)
        }
        return .visitChildren
    }
}


let root                       =                        /* Workspace or view root    */
    URL(fileURLWithPath: CommandLine.arguments[1])
let paths                      =                        /* Source filesystem paths   */
    FileManager.default.enumerator(at: root.appendingPathComponent("Src"), includingPropertiesForKeys: nil)!
var inventory: [[String: Any]] = []                     /* Verified source inventory */

for case let file as URL in paths where file.pathExtension == "swift"
{
    let text    = try String(contentsOf: file, encoding: .utf8)         /* Text being processed   */
    let visitor = Inventory(viewMode: .sourceAccurate)                  /* Swift syntax traversal */

    visitor.walk(Parser.parse(source: text))
    inventory.append(["file": String(file.path.dropFirst(root.path.count + 1)),
                      "models": visitor.models, "key_segments": visitor.keys.sorted()])
}

let output =    /* Operation output */
    try JSONSerialization.data(
        withJSONObject: inventory.sorted
        {
            ($0["file"] as! String) < ($1["file"] as! String)
        },
        options: [.sortedKeys]
    )

FileHandle.standardOutput.write(output)
