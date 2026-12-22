import Foundation

/// Error con mensaje en español para mostrar en alertas.
struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Conexión global a los datos, igual que db.DB en Avante: se configura una vez con `connect()`
/// y el resto de la app usa `Db.auth` y `Db.firestore`.
/// Los datos viven en Appwrite Cloud (ver DB/Appwrite). Las clases conservan la forma de Firebase
/// para que los models no cambien.
enum Db {
    private(set) static var auth: Auth!
    private(set) static var firestore: Firestore!

    static func connect() {
        auth = Auth.auth()
        firestore = Firestore.firestore()
    }

    // Atajos de colecciones (mismas rutas que en la versión Expo; DB/Appwrite/Tables.swift las traduce a tablas).
    static func users() -> CollectionReference { firestore.collection("users") }
    static func user(_ uid: String) -> DocumentReference { users().document(uid) }
    static func userCol(_ uid: String, _ name: String) -> CollectionReference { user(uid).collection(name) }
    static func profiles() -> CollectionReference { firestore.collection("profiles") }
    static func posts() -> CollectionReference { firestore.collection("posts") }
    static func challenges() -> CollectionReference { firestore.collection("challenges") }
    static func reports() -> CollectionReference { firestore.collection("reports") }

    /// Transacción con un resultado tipado: las lecturas de `body` van a la red al momento (fuera del
    /// hilo principal) y sus escrituras se aplican en orden al terminar. Lo que lance `body` se reporta tal cual.
    static func transaction<T>(_ body: @escaping (Transaction) throws -> T) async throws -> T {
        let tx = Transaction()
        let value: T = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    continuation.resume(returning: try body(tx))
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        try await tx.commit()
        return value
    }
}

/// Las escuchas en tiempo real de un handler; se cancelan solas al liberarse.
final class Listeners {
    private var registrations: [ListenerRegistration] = []
    func add(_ registration: ListenerRegistration) { registrations.append(registration) }
    func removeAll() {
        registrations.forEach { $0.remove() }
        registrations = []
    }
    deinit { registrations.forEach { $0.remove() } }

    /// Escucha una consulta; el handler siempre corre en el hilo principal.
    func watch(_ query: Query, _ handler: @escaping @MainActor (QuerySnapshot?, Error?) -> Void) {
        add(query.addSnapshotListener { snap, error in
            Task { @MainActor in handler(snap, error) }
        })
    }

    /// Escucha un documento; el handler siempre corre en el hilo principal.
    func watch(_ doc: DocumentReference, _ handler: @escaping @MainActor (DocumentSnapshot?, Error?) -> Void) {
        add(doc.addSnapshotListener { snap, error in
            Task { @MainActor in handler(snap, error) }
        })
    }
}

typealias Fields = [String: Any]

extension DocumentSnapshot {
    /// Datos del documento; los serverTimestamp() pendientes se leen con la hora estimada.
    var fields: Fields { data(with: .estimate) ?? [:] }
}

extension Dictionary where Key == String, Value == Any {
    func str(_ key: String, _ fallback: String = "") -> String {
        switch self[key] {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        default: return fallback
        }
    }

    func int(_ key: String, _ fallback: Int = 0) -> Int {
        switch self[key] {
        case let n as NSNumber: return n.intValue
        case let s as String: return Int(s) ?? fallback
        default: return fallback
        }
    }

    func bool(_ key: String) -> Bool { (self[key] as? Bool) == true }

    func date(_ key: String) -> Date? { (self[key] as? Timestamp)?.dateValue() }

    func strings(_ key: String) -> [String] { (self[key] as? [Any])?.compactMap { $0 as? String } ?? [] }

    func map(_ key: String) -> Fields { self[key] as? Fields ?? [:] }
}

/// Códigos de error con la forma de Firebase (DB/Appwrite los traduce desde Appwrite).
enum FirebaseErrors {
    static func authCode(_ error: Error) -> Int? {
        let ns = error as NSError
        return ns.domain == "FIRAuthErrorDomain" ? ns.code : nil
    }

    static func isPermissionDenied(_ error: Error) -> Bool {
        let ns = error as NSError
        return ns.domain == "FIRFirestoreErrorDomain" && ns.code == 7
    }
}
