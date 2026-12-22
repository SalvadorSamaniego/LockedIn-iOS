import Foundation
import CryptoKit

/*
 * Conexión con Appwrite Cloud por REST (sin el SDK), igual que la versión Android.
 * La sesión vive en la cookie que Appwrite pone al iniciar sesión (HTTPCookieStorage la guarda
 * entre aperturas de la app). Si Appwrite manda la cookie de respaldo (X-Fallback-Cookies),
 * también se guarda y se manda en cada petición.
 */

enum AppwriteConfig {
    static let endpoint = "https://sfo.cloud.appwrite.io/v1"
    static let project = "6b29ae90002bd31fa089"
    static let database = "lockedin"
    static let bucket = "fotos"
}

/// Error que devuelve Appwrite ({ message, code, type }).
struct AppwriteError: LocalizedError {
    let message: String
    let code: Int
    let type: String
    var errorDescription: String? { message }
}

/// Sin conexión o el servidor no respondió.
struct NetworkError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

enum Http {
    static let session: URLSession = {
        let config = URLSessionConfiguration.default
        config.httpCookieStorage = HTTPCookieStorage.shared
        config.httpCookieAcceptPolicy = .always
        config.httpShouldSetCookies = true
        config.timeoutIntervalForRequest = 30
        return URLSession(configuration: config)
    }()

    static let origin = "appwrite-ios://\(Bundle.main.bundleIdentifier ?? "com.lockedin.app")"

    private static let fallbackKey = "lockedin-appwrite-fallback-cookies"

    /// Cookie de respaldo de la sesión (JSON con a_session_<proyecto>), si Appwrite la mandó.
    static var fallbackCookies: String? {
        get { UserDefaults.standard.string(forKey: fallbackKey) }
        set { UserDefaults.standard.set(newValue, forKey: fallbackKey) }
    }

    /// Secreto de la sesión, para autenticar el WebSocket de Realtime.
    static var sessionSecret: String? {
        guard let raw = fallbackCookies?.data(using: .utf8),
              let map = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any] else { return nil }
        return map["a_session_\(AppwriteConfig.project)"] as? String
    }

    /// Borra la sesión guardada en el teléfono.
    static func clearCookies() {
        fallbackCookies = nil
        guard let url = URL(string: AppwriteConfig.endpoint) else { return }
        HTTPCookieStorage.shared.cookies(for: url)?.forEach { HTTPCookieStorage.shared.deleteCookie($0) }
    }

    static func request(_ method: String, _ path: String, json: Any? = nil) -> URLRequest {
        var req = URLRequest(url: URL(string: AppwriteConfig.endpoint + path)!)
        req.httpMethod = method
        req.setValue(AppwriteConfig.project, forHTTPHeaderField: "X-Appwrite-Project")
        req.setValue(origin, forHTTPHeaderField: "Origin")
        if let fallback = fallbackCookies { req.setValue(fallback, forHTTPHeaderField: "X-Fallback-Cookies") }
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: jsonSafe(json))
        }
        return req
    }

    private static func parse(_ data: Data?, _ response: URLResponse?, _ error: Error?) throws -> Fields {
        if let error { throw NetworkError(message: error.localizedDescription) }
        guard let http = response as? HTTPURLResponse else { throw NetworkError(message: "Sin respuesta del servidor") }
        if let fallback = http.value(forHTTPHeaderField: "X-Fallback-Cookies"), !fallback.isEmpty, fallback != "[]" {
            fallbackCookies = fallback
        }
        var json: Fields = [:]
        if let data, !data.isEmpty, let object = (try? JSONSerialization.jsonObject(with: data)) as? Fields {
            json = object
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AppwriteError(
                message: json["message"] as? String ?? "Error \(http.statusCode)",
                code: (json["code"] as? NSNumber)?.intValue ?? http.statusCode,
                type: json["type"] as? String ?? ""
            )
        }
        return json
    }

    static func send(_ req: URLRequest) async throws -> Fields {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw NetworkError(message: error.localizedDescription)
        }
        return try parse(data, response, nil)
    }

    /// Versión que espera la respuesta en el mismo hilo (solo para lecturas dentro de transacciones,
    /// que nunca corren en el hilo principal).
    static func sendBlocking(_ req: URLRequest) throws -> Fields {
        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<Fields, Error> = .failure(NetworkError(message: "Sin conexión"))
        session.dataTask(with: req) { data, response, error in
            result = Result { try parse(data, response, error) }
            semaphore.signal()
        }.resume()
        semaphore.wait()
        return try result.get()
    }

    @discardableResult static func get(_ path: String) async throws -> Fields { try await send(request("GET", path)) }
    @discardableResult static func post(_ path: String, _ json: Fields) async throws -> Fields { try await send(request("POST", path, json: json)) }
    @discardableResult static func patch(_ path: String, _ json: Fields) async throws -> Fields { try await send(request("PATCH", path, json: json)) }
    @discardableResult static func delete(_ path: String) async throws -> Fields { try await send(request("DELETE", path)) }
    static func getBlocking(_ path: String) throws -> Fields { try sendBlocking(request("GET", path)) }

    /// Sube un archivo (multipart) al bucket.
    @discardableResult
    static func upload(bucket: String, fileId: String, name: String, data: Data, mime: String, permissions: [String]) async throws -> Fields {
        let boundary = "LockedIn-\(UUID().uuidString)"
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".data(using: .utf8)!)
        }
        field("fileId", fileId)
        permissions.forEach { field("permissions[]", $0) }
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(name)\"\r\nContent-Type: \(mime)\r\n\r\n".data(using: .utf8)!)
        body.append(data)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)

        var req = request("POST", "/storage/buckets/\(bucket)/files")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        return try await send(req)
    }
}

/// Permisos y roles de Appwrite.
enum Perm {
    static func read(_ role: String) -> String { "read(\"\(role)\")" }
    static func update(_ role: String) -> String { "update(\"\(role)\")" }
    static func delete(_ role: String) -> String { "delete(\"\(role)\")" }
    static func user(_ id: String) -> String { "user:\(id)" }
    static let users = "users"
    static let any = "any"

    /// Dueño: leer, cambiar y borrar.
    static func owner(_ uid: String) -> [String] { [read(user(uid)), update(user(uid)), delete(user(uid))] }
}

/// Consultas de Appwrite en su formato JSON.
enum AQuery {
    private static func q(_ method: String, _ attribute: String? = nil, _ values: [Any]? = nil) -> String {
        var object: Fields = ["method": method]
        if let attribute { object["attribute"] = attribute }
        if let values { object["values"] = values }
        let data = (try? JSONSerialization.data(withJSONObject: jsonSafe(object))) ?? Data()
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func equal(_ attribute: String, _ value: Any) -> String { q("equal", attribute, [value]) }
    static func contains(_ attribute: String, _ value: Any) -> String { q("contains", attribute, [value]) }
    static func orderAsc(_ attribute: String) -> String { q("orderAsc", attribute) }
    static func orderDesc(_ attribute: String) -> String { q("orderDesc", attribute) }
    static func limit(_ n: Int) -> String { q("limit", nil, [n]) }
}

/// ID válido para Appwrite (máx. 36, sin caracteres raros) a partir de una ruta.
func hashId(_ source: String) -> String {
    String(SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined().prefix(32))
}

func isValidId(_ id: String) -> Bool {
    id.range(of: "^[a-zA-Z0-9][a-zA-Z0-9._-]{0,35}$", options: .regularExpression) != nil
}

/// Codifica un segmento de URL o un parámetro (todo menos letras, números y -._~).
func encodePath(_ segment: String) -> String {
    var allowed = CharacterSet.alphanumerics
    allowed.insert(charactersIn: "-._~")
    return segment.addingPercentEncoding(withAllowedCharacters: allowed) ?? segment
}

/// Convierte un valor de la app a algo que JSONSerialization acepta.
func jsonSafe(_ value: Any?) -> Any {
    switch value {
    case nil: return NSNull()
    case let t as Timestamp: return Int64(t.dateValue().timeIntervalSince1970 * 1000)
    case let d as Date: return Int64(d.timeIntervalSince1970 * 1000)
    case let map as [String: Any]: return map.mapValues { jsonSafe($0) }
    case let list as [Any]: return list.map { jsonSafe($0) }
    case let some?:
        if some is NSNull || some is String || some is NSNumber { return some }
        if let b = some as? Bool { return b }
        if let i = some as? Int { return i }
        if let i = some as? Int64 { return i }
        if let d = some as? Double { return d }
        return "\(some)"
    }
}

/// Firma estable de un valor (para saber si una consulta cambió).
func signature(_ value: Any?) -> String {
    guard let data = try? JSONSerialization.data(withJSONObject: ["v": jsonSafe(value)], options: [.sortedKeys]) else { return "" }
    return String(data: data, encoding: .utf8) ?? ""
}
