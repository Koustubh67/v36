import Foundation
import FirebaseDatabase

/// Owns one Realtime Database listener and removes it when cancelled or deallocated,
/// so a screen going away can never leak a live observer.
final class DatabaseObservation {
    private var query: DatabaseQuery?
    private let handle: DatabaseHandle

    init(query: DatabaseQuery, handle: DatabaseHandle) {
        self.query = query
        self.handle = handle
    }

    func cancel() {
        query?.removeObserver(withHandle: handle)
        query = nil
    }

    deinit {
        cancel()
    }
}

/// Converts Codable models to and from the plain dictionaries the database stores.
enum DatabaseCodec {
    static func encode<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw EncodingError.invalidValue(value, .init(codingPath: [], debugDescription: "Expected an object"))
        }
        return object
    }

    static func decode<T: Decodable>(_ type: T.Type, from value: Any) -> T? {
        guard JSONSerialization.isValidJSONObject(value),
              let data = try? JSONSerialization.data(withJSONObject: value)
        else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
