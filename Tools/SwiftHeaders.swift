// -------------------------------------------------------------------------------------------------
// @file       SwiftHeaders.swift
// @brief      Extract declaration signatures and attached documentation for the QA runner
// @details    Uses the active toolchain's parser to visit every conditional compilation branch
//             without importing or executing any application code
//
// -------------------------------------------------------------------------------------------------
import Foundation
import SwiftParser
import SwiftSyntax

///
/// One source location and the documentation contract implied by its Swift declaration
///
/// @section    Purpose
///     Pass names, argument directions and result types to the checker without parsing Swift in Python
///
struct Header: Encodable {
    let kind: String
    let line: Int
    let bodyEnd: Int?
    let leading: String
    let name: String
    let parameters: [String]
    let result: String
    let throwing: Bool
}

///
/// Visitor for the eight header categories covered by the project style guide
///
/// @section    Purpose
///     Resolve the enclosing path of nested members and distinguish accessor blocks from closures
///
final class Inventory: SyntaxAnyVisitor {
    let locations: SourceLocationConverter
    var headers: [Header] = []

    ///
    /// @fcn        Inventory.init(_:tree:)
    /// @brief      Set up line reporting for one parsed source file
    /// @details    Source-accurate traversal includes inactive branches of conditional compilation
    ///
    /// @param[in]  path  Repository-relative source path
    /// @param[in]  tree  Parsed file including comments
    ///
    /// @return     (Inventory) Visitor ready to walk this file
    ///
    init(_ path: String, tree: SourceFileSyntax) {
        locations = SourceLocationConverter(fileName: path, tree: tree)
        super.init(viewMode: .sourceAccurate)
    }


    ///
    /// @fcn        Inventory.visitAny(_:)
    /// @brief      Collect explicit declarations that require a documentation header
    /// @details    Keep walking function bodies to include local functions and nested types
    ///
    /// @param[in]  node  Current syntax node
    ///
    /// @return     (SyntaxVisitorContinueKind) Continue into child nodes
    ///
    override func visitAny(_ node: Syntax) -> SyntaxVisitorContinueKind {
        switch node.as(SyntaxEnum.self) {
        case .classDecl(let item): record(node, "class", item.name.text)
        case .structDecl(let item): record(node, "struct", item.name.text)
        case .enumDecl(let item): record(node, "enum", item.name.text)
        case .protocolDecl(let item): record(node, "protocol", item.name.text)
        case .functionDecl(let item): record(node, "func", item.name.text, item.signature)
        case .initializerDecl(let item): record(node, "init", "init", item.signature)
        case .variableDecl(let item) where node.parent?.is(MemberBlockItemSyntax.self) == true:
            for binding in item.bindings where binding.accessorBlock != nil {
                record(node, "property", binding.pattern.trimmedDescription,
                       propertyType: binding.typeAnnotation?.type.trimmedDescription)
            }
        default: break
        }
        return .visitChildren
    }


    ///
    /// @fcn        Inventory.record(_:_:_:_:propertyType:)
    /// @brief      Assemble the documentation expected at a declaration
    /// @details    External labels distinguish overloads while internal names describe parameters
    ///
    /// @param[in]  node          Declaration including its leading trivia
    /// @param[in]  kind          Category used in the coverage report
    /// @param[in]  member        Base name before argument labels
    /// @param[in]  signature     Callable signature when present
    /// @param[in]  propertyType  Explicit type of a computed or observed property
    ///
    /// @return     (Void) Appends a record for the checker
    ///
    private func record(_ node: Syntax, _ kind: String, _ member: String,
                        _ signature: FunctionSignatureSyntax? = nil, propertyType: String? = nil) {
        var owners: [String] = []
        var parent = node.parent
        while let scope = parent {
            switch scope.as(SyntaxEnum.self) {
            case .extensionDecl(let item): owners.append(item.extendedType.trimmedDescription)
            case .classDecl(let item): owners.append(item.name.text)
            case .structDecl(let item): owners.append(item.name.text)
            case .enumDecl(let item): owners.append(item.name.text)
            case .protocolDecl(let item): owners.append(item.name.text)
            case .functionDecl(let item): owners.append(item.name.text)
            case .initializerDecl: owners.append("init")
            case .variableDecl(let item):
                if let binding = item.bindings.first { owners.append(binding.pattern.trimmedDescription) }
            default: break
            }
            parent = scope.parent
        }
        var name = (owners.reversed() + [member]).joined(separator: ".")
        let args = signature?.parameterClause.parameters
        if let args, !args.isEmpty {
            name += "(" + args.map { $0.firstName.text + ":" }.joined() + ")"
        }
        let parameters: [String] = args?.map { parameter in
            let direction = parameter.type.firstToken(viewMode: .sourceAccurate)?.text == "inout"
                ? "[in,out]" : "[in]"
            return "@param" + direction + " " + (parameter.secondName ?? parameter.firstName).text
        } ?? []
        var result = propertyType ?? signature?.returnClause?.type.trimmedDescription ?? "Void"
        if let initializer = node.as(InitializerDeclSyntax.self) {
            result = (owners.first ?? "Self") + (initializer.optionalMark == nil ? "" : "?")
        }
        let hasBody = kind == "class" || node.as(FunctionDeclSyntax.self)?.body != nil
            || node.as(InitializerDeclSyntax.self)?.body != nil
        let bodyEnd = hasBody ? locations.location(for: node.endPositionBeforeTrailingTrivia).line : nil
        headers.append(Header(kind: kind, line: locations.location(for: node.positionAfterSkippingLeadingTrivia).line,
                              bodyEnd: bodyEnd, leading: node.leadingTrivia.description, name: name, parameters: parameters,
                              result: result, throwing: signature?.effectSpecifiers?.throwsClause != nil))
    }
}


let paths = try JSONDecoder().decode([String].self, from: FileHandle.standardInput.readDataToEndOfFile())
var inventory: [String: [Header]] = [:]
for path in paths {
    let source = try String(contentsOfFile: path, encoding: .utf8)
    let tree = Parser.parse(source: source)
    if tree.hasError {
        FileHandle.standardError.write(Data("\(path): error: Swift parsing failed\n".utf8))
        exit(1)
    }
    let visitor = Inventory(path, tree: tree)
    visitor.walk(tree)
    inventory[path] = visitor.headers
}
FileHandle.standardOutput.write(try JSONEncoder().encode(inventory))
