import Foundation

/// A document in the library folder. `knownFields` names every field this version reads and writes.
public protocol LibraryDocument: Codable, Identifiable, Sendable where ID == UUID {
    static var knownFields: any CodingKey.Type { get }
}

/// What a later version of the app added to a document, kept so saving it here doesn't erase it.
struct UnknownFields: Hashable, Sendable, Encodable, DecodableWithConfiguration {
    private var values: [String: JSONValue] = [:]

    init() {}

    init(from decoder: Decoder, configuration known: any CodingKey.Type) throws {
        let container = try decoder.container(keyedBy: FieldName.self)
        for key in container.allKeys where known.init(stringValue: key.stringValue) == nil {
            values[key.stringValue] = try? container.decode(JSONValue.self, forKey: key)
        }
    }

    func encode(to encoder: Encoder) throws {
        guard !values.isEmpty else { return }
        var container = encoder.container(keyedBy: FieldName.self)
        for (name, value) in values { try container.encode(value, forKey: FieldName(stringValue: name)) }
    }

    mutating func fill(from other: UnknownFields) {
        values.merge(other.values) { mine, _ in mine }
    }

    /// `document` with the unknown fields only `other` has. Nothing to add returns the same bytes.
    static func filling(_ document: Data, from other: Data, known: any CodingKey.Type) -> Data {
        let decoder = JSONDecoder()
        guard let extra = try? decoder.decode(UnknownFields.self, from: other, configuration: known), !extra.values.isEmpty,
              let fields = try? decoder.decode(UnknownFields.self, from: document, configuration: NoFields.self) else { return document }
        var filled = fields
        filled.fill(from: extra)
        return filled == fields ? document : (try? RecipeCoding.makeEncoder().encode(filled)) ?? document
    }
}

private enum NoFields: CodingKey {}

private struct FieldName: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

private enum JSONValue: Hashable, Sendable, Codable {
    case null, bool(Bool), decimal(Decimal), double(Double), string(String), array([JSONValue]), object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Decimal.self) {
            self = .decimal(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .decimal(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}
