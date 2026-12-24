// -------------------------------------------------------------------------------------------------
// @file       ContractCodecProbe.swift
// @brief      Exercise portable JSON and content-envelope Codable round trips
// @details    Supported User Data Model versions: 1.0, final specification. Local prototype only;
//             input validation belongs to the shared schema/semantic runner. Not an application
//             migration adapter, sync engine, or authorization boundary
//
// -------------------------------------------------------------------------------------------------
import Foundation

///
/// Retains complete JSON payloads without dropping nested or future fields
///
/// @section    Purpose
///     Separate a codec round trip from legacy Kanban model reconstruction
///
indirect enum PortableJSONValue: Codable
{
    case object([String: PortableJSONValue])
    case array([PortableJSONValue])
    case string(String)
    case number(Decimal)
    case boolean(Bool)
    case null

    ///
    /// @fcn        PortableJSONValue.init(from:)
    /// @brief      Decode a JSON value while preserving nulls and nested containers
    /// @details    Reads the encoded representation and reconstructs PortableJSONValue from its
    ///             stored values
    ///
    /// @param[in]  decoder  Source JSON decoder
    ///
    /// @return     (PortableJSONValue) Initialized portable value
    ///
    /// @throws     Propagates errors from the throwing calls in init
    ///
    init(from decoder: Decoder) throws
    {
        let value = try decoder.singleValueContainer()          /* Value being processed */

        if value.decodeNil()
        {
            self = .null
        }
        else if let boolean = try? value.decode(Bool.self)
        {
            self = .boolean(boolean)
        }
        else if let text = try? value.decode(String.self)
        {
            self = .string(text)
        }
        else if let object = try? value.decode([String: PortableJSONValue].self)
        {
            self = .object(object)
        }
        else if let array = try? value.decode([PortableJSONValue].self)
        {
            self = .array(array)
        }
        else
        {
            self = .number(try value.decode(Decimal.self))
        }
    }


    ///
    /// @fcn        PortableJSONValue.encode(to:)
    /// @brief      Encode retained JSON without reducing nested content to known fields
    /// @details    Maps each case to its encode, including `null`, `boolean` and `string`
    ///
    /// @param[in]  encoder  Destination JSON encoder
    ///
    /// @return     (Void) Void; throws on unsupported numeric representation
    ///
    /// @throws     Propagates errors from the throwing calls in encode
    ///
    func encode(to encoder: Encoder) throws
    {
        var value = encoder.singleValueContainer()      /* Value being processed */

        switch self
        {
        case .null:
            try value.encodeNil()
        case .boolean(let boolean):
            try value.encode(boolean)
        case .string(let text):
            try value.encode(text)
        case .number(let number):
            try value.encode(number)
        case .object(let object):
            try value.encode(object)
        case .array(let array):
            try value.encode(array)
        }
    }
}

///
/// Decodes the content envelope while retaining its entire schema-validated payload
///
/// @section    Purpose
///     Exercise shared wire names independently of platform-specific app models
///
struct PortableContentDocument: Codable
{
    let modelVersion:   String                          /* Model version            */
    let schemaVersion:  Int                             /* Schema version           */
    let recordType:     String                          /* Record type              */
    let id:             String                          /* Record or view identity  */
    let workspaceID:    String                          /* Workspace ID             */
    let payload:        [String: PortableJSONValue]     /* Canonical record payload */

    ///
    /// Coding keys for PortableContentDocument
    ///
    /// @section    Purpose
    ///     Map prototype envelope fields to the published wire-format names
    ///
    enum CodingKeys: String, CodingKey
    {
        case modelVersion = "user_data_model_version"
        case schemaVersion = "payload_schema_version"
        case recordType = "record_type"
        case id
        case workspaceID = "workspace_id"
        case payload
    }
}

///
/// Fixture case
///
/// @section    Purpose
///     Describes a shared fixture expectation without defining runtime sync behavior
///
struct FixtureCase: Decodable
{
    let file:   String          /* File being processed         */
    let schema: String          /* Contract schema under review */
    let valid:  Bool            /* Accepted input value         */
}

///
/// Fixture manifest
///
/// @section    Purpose
///     Retains the shared fixture list consumed by prototype codecs
///
struct FixtureManifest: Decodable
{
    let cases: [FixtureCase]    /* Supported enum cases */
}

///
/// @fcn        roundTripFixtures(fixtures:output:)
/// @brief      Write valid shared fixtures through Swift codecs for independent comparison
/// @details    Requires `URL(fileURLWithPath: fixture.file).lastPathComponent == fixture.file`
///             before continuing
///
/// @param[in]  fixtures  Input folder containing manifest.json
/// @param[in]  output    Caller-supplied temporary output folder
///
/// @return     (Int) Number of emitted fixture files
///
/// @throws     Reports `CocoaError`
///
func roundTripFixtures(fixtures: URL, output: URL) throws -> Int
{
    let decoder = JSONDecoder()         /* JSON decoding configuration */
    let encoder = JSONEncoder()         /* JSON encoding configuration */

    encoder.outputFormatting = [.sortedKeys, .prettyPrinted]

    let manifest = try decoder.decode(          /* Package inventory and hashes */
        FixtureManifest.self,
        from: Data(contentsOf: fixtures.appendingPathComponent("manifest.json")))

    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

    let contentSchemas = Set([          /* Content schemas */
        "card.schema.json",
        "list.schema.json",
        "collection.schema.json",
        "calendar-week.schema.json",
        "calendar-index.schema.json",
        "daily-plan.schema.json",
        "weekly-review.schema.json",
        "periodic-review.schema.json",
        "planning-template.schema.json",
        "template-library.schema.json",
        "review-rhythm.schema.json",
        "asset.schema.json",
        "account.schema.json",
        "user-profile.schema.json",
        "label-category.schema.json",
        "label.schema.json",
        "studio-settings.schema.json",
        "studio-artwork.schema.json",
        "today-shortcuts.schema.json",
        "workspace-display-preferences.schema.json",
                "workspace.schema.json",
                "user-preferences.schema.json",
                "content-selection.schema.json",
                "unavailable-reference.schema.json"
    ])
    var count = 0       /* Number of entries */

    for fixture in manifest.cases where fixture.valid
    {
        guard URL(fileURLWithPath: fixture.file).lastPathComponent == fixture.file else
        {
            throw CocoaError(.fileReadInvalidFileName)
        }

        let input =                                                             /* Source operation input */
            try Data(contentsOf: fixtures.appendingPathComponent(fixture.file))
        let result: Data                                                        /* Result being assembled */

        if contentSchemas.contains(fixture.schema)
        {
            result = try encoder.encode(decoder.decode(PortableContentDocument.self, from: input))
        }
        else
        {
            result = try encoder.encode(decoder.decode(PortableJSONValue.self, from: input))
        }
        try result.write(to: output.appendingPathComponent(fixture.file), options: .atomic)

        count += 1
    }
    return count
}


// Execute only as a standalone tooling probe, outside the Plenact app target
do
{
    guard CommandLine.arguments.count == 3 else
    {
        throw CocoaError(.fileReadInvalidFileName)
    }

    let count = try roundTripFixtures(                                  /* Number of entries */
        fixtures: URL(fileURLWithPath: CommandLine.arguments[1]),
        output: URL(fileURLWithPath: CommandLine.arguments[2]))

    print("Swift emitted \(count) valid fixture round trips.")
}
catch
{
    fputs("Swift codec probe failed: \(error)\n", stderr)
    exit(1)
}
