// CryptoKit 的 Linux 类型检查桩（仅供 swiftc -typecheck，不可运行）
// 目标：让 import CryptoKit 的源码在 Linux 上过类型检查，抓低级错误。
import Foundation

public protocol ContiguousBytesStub {
    func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R
}

extension Data: ContiguousBytesStub {}
extension Array: ContiguousBytesStub where Element == UInt8 {}

public struct SymmetricKey: Equatable {
    public enum Size {
        case bits128, bits192, bits256
    }
    public init(size: Size) { fatalError("stub") }
    public init<D: ContiguousBytesStub>(data: D) { fatalError("stub") }
    public init(data: Data) { fatalError("stub") }
    public var bitCount: Int { fatalError("stub") }
    public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
        fatalError("stub")
    }
}

public enum AES {
    public struct GCM {
        public struct Nonce: ContiguousBytesStub {
            public init<D: ContiguousBytesStub>(data: D) throws { fatalError("stub") }
            public init(data: Data) throws { fatalError("stub") }
            public var data: Data { fatalError("stub") }
            public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
                fatalError("stub")
            }
        }

        public struct SealedBox: ContiguousBytesStub {
            public init<C: ContiguousBytesStub, T: ContiguousBytesStub, N: ContiguousBytesStub>(
                nonce: N, ciphertext: C, tag: T
            ) { fatalError("stub") }
            public init<C: ContiguousBytesStub>(combined: C) throws { fatalError("stub") }
            public init(combined: Data) throws { fatalError("stub") }
            public var nonce: Nonce { fatalError("stub") }
            public var ciphertext: Data { fatalError("stub") }
            public var tag: Data { fatalError("stub") }
            public var combined: Data? { fatalError("stub") }
            public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
                fatalError("stub")
            }
        }

        public static func seal<Plaintext: ContiguousBytesStub, AuthenticatedData: ContiguousBytesStub>(
            _ message: Plaintext, using key: SymmetricKey, nonce: Nonce? = nil,
            authenticating authenticatedData: AuthenticatedData
        ) throws -> SealedBox { fatalError("stub") }

        public static func seal<Plaintext: ContiguousBytesStub>(
            _ message: Plaintext, using key: SymmetricKey, nonce: Nonce? = nil
        ) throws -> SealedBox { fatalError("stub") }

        public static func open<AuthenticatedData: ContiguousBytesStub>(
            _ sealedBox: SealedBox, using key: SymmetricKey,
            authenticating authenticatedData: AuthenticatedData
        ) throws -> Data { fatalError("stub") }

        public static func open(_ sealedBox: SealedBox, using key: SymmetricKey) throws -> Data {
            fatalError("stub")
        }
    }
}

public protocol HashFunction {
    associatedtype Digest
}
public protocol MessageAuthenticationCode {}

public struct SHA256: HashFunction {
    public struct Digest {
        public var description: String { fatalError("stub") }
    }
    public static func hash(data: Data) -> Digest { fatalError("stub") }
    public static func hash<D: ContiguousBytesStub>(data: D) -> Digest { fatalError("stub") }
}

public struct SHA384: HashFunction { public struct Digest {} }
public struct SHA512: HashFunction { public struct Digest {} }

public struct HKDF<H: HashFunction> {
    public static func deriveKey(
        inputKeyMaterial: SymmetricKey, salt: Data, info: Data, outputByteCount: Int
    ) -> SymmetricKey { fatalError("stub") }

    public static func deriveKey<Salt: ContiguousBytesStub>(
        inputKeyMaterial: SymmetricKey, salt: Salt, info: Data, outputByteCount: Int
    ) -> SymmetricKey { fatalError("stub") }

    public static func deriveKey(
        inputKeyMaterial: Data, salt: Data?, info: Data, outputByteCount: Int
    ) -> SymmetricKey { fatalError("stub") }
}

public struct HMAC<H: HashFunction> {
    public struct MAC: MessageAuthenticationCode, ContiguousBytesStub {
        public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
            fatalError("stub")
        }
    }
    public init(key: SymmetricKey) { fatalError("stub") }
    public static func authenticationCode(for data: Data, using key: SymmetricKey) -> MAC {
        fatalError("stub")
    }
    public static func isValidAuthenticationCode(_ mac: MAC, authenticating data: Data,
                                                using key: SymmetricKey) -> Bool {
        fatalError("stub")
    }
}

public enum Curve25519 {
    public struct PrivateKey { public init() { fatalError("stub") } }
}
