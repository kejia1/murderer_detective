import Foundation

/// Length-prefixed TCP framing codec (4-byte big-endian UInt32 length + JSON UTF-8 payload).
public enum FrameCodec {
    public static let maxFrameBytes = 8 * 1024 * 1024

    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        let body = try JSONEncoder().encode(value)
        var len = UInt32(body.count).bigEndian
        var frame = Data(capacity: 4 + body.count)
        withUnsafeBytes(of: &len) { frame.append(contentsOf: $0) }
        frame.append(body)
        return frame
    }

    public final class Decoder: @unchecked Sendable {
        private var buffer = Data()
        private let jsonDecoder = JSONDecoder()

        public init() {}

        public func append(_ data: Data) {
            buffer.append(data)
        }

        public func nextFrame<T: Decodable>(as type: T.Type) throws -> T? {
            guard buffer.count >= 4 else { return nil }
            let length: UInt32 = buffer.prefix(4).withUnsafeBytes { raw in
                raw.loadUnaligned(as: UInt32.self).bigEndian
            }
            guard length > 0 && Int(length) <= FrameCodec.maxFrameBytes else {
                buffer.removeAll()
                throw NSError(domain: "FrameCodec", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid frame length \(length)"])
            }
            let total = 4 + Int(length)
            guard buffer.count >= total else { return nil }
            let payload = buffer.subdata(in: 4..<total)
            buffer.removeSubrange(0..<total)
            return try jsonDecoder.decode(T.self, from: payload)
        }
    }
}
