import Foundation
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import FirebaseStorage

/// Error con mensaje en español para mostrar en alertas.
struct AppError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Conexión global a Firebase, igual que db.DB en Avante: se configura una vez con `connect()`
/// y el resto de la app usa `Db.auth`, `Db.firestore` y `Db.storage`.
/// Los valores vienen de Config/Secrets.xcconfig (el equivalente al .env de Expo) vía Info.plist.
enum Db {
    private(set) static var auth: Auth!
    private(set) static var firestore: Firestore!
    private(set) static var storage: Storage!

    static func connect() {
        let info = Bundle.main.infoDictionary ?? [:]
        func value(_ key: String) -> String { (info[key] as? String ?? "").trimmingCharacters(in: .whitespaces) }
        let config = [
            "FIREBASE_API_KEY": value("FirebaseAPIKey"),
            "FIREBASE_PROJECT_ID": value("FirebaseProjectID"),
            "FIREBASE_STORAGE_BUCKET": value("FirebaseStorageBucket"),
            "FIREBASE_MESSAGING_SENDER_ID": value("FirebaseSenderID"),
            "FIREBASE_APP_ID": value("FirebaseAppID"),
        ]
        let missing = config.filter { $0.value.isEmpty }.map(\.key).sorted()
        precondition(missing.isEmpty, "Faltan variables Firebase en Config/Secrets.xcconfig: \(missing.joined(separator: ", "))")

        let options = FirebaseOptions(googleAppID: config["FIREBASE_APP_ID"]!, gcmSenderID: config["FIREBASE_MESSAGING_SENDER_ID"]!)
        options.apiKey = config["FIREBASE_API_KEY"]
        options.projectID = config["FIREBASE_PROJECT_ID"]
        options.storageBucket = config["FIREBASE_STORAGE_BUCKET"]
        if FirebaseApp.app() == nil { FirebaseApp.configure(options: options) }

        auth = Auth.auth()
        firestore = Firestore.firestore()
        storage = Storage.storage()
    }

    // Atajos de colecciones (mismas rutas que en firestore.rules).
    static func users() -> CollectionReference { firestore.collection("users") }
    static func user(_ uid: String) -> DocumentReference { users().document(uid) }
    static func userCol(_ uid: String, _ name: String) -> CollectionReference { user(uid).collection(name) }
    static func profiles() -> CollectionReference { firestore.collection("profiles") }
    static func posts() -> CollectionReference { firestore.collection("posts") }
    static func challenges() -> CollectionReference { firestore.collection("challenges") }
    static func reports() -> CollectionReference { firestore.collection("reports") }

    /// Transacción con un resultado tipado. Lo que lance `body` se reporta como error de la transacción.
    static func transaction<T>(_ body: @escaping (Transaction) throws -> T) async throws -> T {
        let result = try await firestore.runTransaction { tx, errorPointer -> Any? in
            do {
                return try body(tx) as Any
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        guard let value = result as? T else { throw AppError("No se pudo completar la operación.") }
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

/// Códigos de error de Firebase sin depender de la versión del SDK.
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
