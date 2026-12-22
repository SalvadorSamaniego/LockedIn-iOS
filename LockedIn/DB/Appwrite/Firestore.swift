import Foundation

/*
 * API con la misma forma que el SDK de Firestore (colecciones, documentos, consultas, listeners,
 * lotes y transacciones), guardando en Appwrite. Los models no cambian: usan estas clases.
 *
 * Diferencias con Firestore (igual que en Android):
 *  - Los lotes y transacciones se aplican en orden, no de forma atómica.
 *  - likes, comments y participantCount los cuenta la función `contadores` en el servidor.
 *  - createdAt es la fecha de creación de la fila ($createdAt).
 */

// MARK: - Tipos de valor

/// Fecha guardada (equivale a Timestamp de Firebase).
final class Timestamp: Equatable {
    private let date: Date
    init(date: Date) { self.date = date }
    func dateValue() -> Date { date }
    static func == (a: Timestamp, b: Timestamp) -> Bool { a.date == b.date }
}

/// Valores especiales al escribir (serverTimestamp, increment, arrayUnion, arrayRemove, delete).
final class FieldValue {
    fileprivate enum Kind {
        case serverTimestamp
        case delete
        case increment(Int64)
        case arrayUnion([Any])
        case arrayRemove([Any])
    }

    fileprivate let kind: Kind
    private init(_ kind: Kind) { self.kind = kind }

    static func serverTimestamp() -> FieldValue { FieldValue(.serverTimestamp) }
    static func delete() -> FieldValue { FieldValue(.delete) }
    static func increment(_ by: Int64) -> FieldValue { FieldValue(.increment(by)) }
    static func arrayUnion(_ items: [Any]) -> FieldValue { FieldValue(.arrayUnion(items)) }
    static func arrayRemove(_ items: [Any]) -> FieldValue { FieldValue(.arrayRemove(items)) }
}

enum ServerTimestampBehavior { case none, estimate, previous }
enum AggregateSource { case server }

/// Escucha activa; `remove()` la detiene.
protocol ListenerRegistration: AnyObject {
    func remove()
}

private final class Registration: ListenerRegistration {
    private var onRemove: (() -> Void)?
    init(_ onRemove: @escaping () -> Void) { self.onRemove = onRemove }
    func remove() {
        onRemove?()
        onRemove = nil
    }
}

/// Errores de Appwrite y de red → NSError con los mismos códigos que Firestore
/// (FirebaseErrors.isPermissionDenied sigue funcionando).
func firestoreError(_ error: Error) -> Error {
    switch error {
    case let e as AppwriteError:
        let code: Int
        switch e.code {
        case 404: code = 5          // NOT_FOUND
        case 401, 403: code = 7     // PERMISSION_DENIED
        case 409: code = 10         // ABORTED
        default: code = 2           // UNKNOWN
        }
        return NSError(domain: "FIRFirestoreErrorDomain", code: code, userInfo: [NSLocalizedDescriptionKey: e.message])
    case is NetworkError:
        return NSError(domain: "FIRFirestoreErrorDomain", code: 14, userInfo: [NSLocalizedDescriptionKey: "Revisa tu conexión e inténtalo de nuevo."])
    default:
        return error
    }
}

private func firestoreCall<T>(_ body: () async throws -> T) async throws -> T {
    do { return try await body() } catch { throw firestoreError(error) }
}

// MARK: - Conversión de valores

private func same(_ a: Any?, _ b: Any?) -> Bool {
    signature(a) == signature(b)
}

private func int64(_ value: Any?) -> Int64 {
    switch value {
    case let n as NSNumber: return n.int64Value
    case let i as Int: return Int64(i)
    case let i as Int64: return i
    default: return 0
    }
}

private func resolve(_ current: Any?, _ value: Any) -> Any? {
    if let special = value as? FieldValue {
        switch special.kind {
        case .serverTimestamp: return Timestamp(date: Date())
        case .delete: return nil
        case .increment(let by): return int64(current) + by
        case .arrayUnion(let items):
            var list = current as? [Any] ?? []
            for item in items where !list.contains(where: { same($0, item) }) { list.append(item) }
            return list
        case .arrayRemove(let items):
            return (current as? [Any] ?? []).filter { existing in !items.contains(where: { same($0, existing) }) }
        }
    }
    if let map = value as? Fields {
        let base = current as? Fields
        var out: Fields = [:]
        for (k, v) in map { out[k] = resolve(base?[k], v) }
        return out
    }
    if let date = value as? Date { return Timestamp(date: date) }
    return value
}

private func isDelete(_ value: Any) -> Bool {
    if let special = value as? FieldValue, case .delete = special.kind { return true }
    return false
}

/// Aplica campos (con "a.b" como ruta si `dotted`) sobre un mapa.
private func applyFields(_ target: inout Fields, _ fields: Fields, dotted: Bool) {
    for (key, value) in fields {
        let parts = dotted ? key.components(separatedBy: ".") : [key]
        setPath(&target, parts[...], value)
    }
}

private func setPath(_ node: inout Fields, _ parts: ArraySlice<String>, _ value: Any) {
    guard let head = parts.first else { return }
    if parts.count == 1 {
        if isDelete(value) { node.removeValue(forKey: head) } else { node[head] = resolve(node[head], value) }
        return
    }
    var child = node[head] as? Fields ?? [:]
    setPath(&child, parts.dropFirst(), value)
    node[head] = child
}

/// setData(merge: true): mezcla mapas anidados en lugar de reemplazarlos.
private func mergeInto(_ target: inout Fields, _ data: Fields) {
    for (k, v) in data {
        if let map = v as? Fields, var existing = target[k] as? Fields {
            mergeInto(&existing, map)
            target[k] = existing
        } else if isDelete(v) {
            target.removeValue(forKey: k)
        } else {
            target[k] = resolve(target[k], v)
        }
    }
}

private let isoFractional: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
}()
private let isoPlain = ISO8601DateFormatter()

/// Fila de Appwrite ↔ datos estilo Firestore.
enum Codec {
    /// Fila → mapa que leen los models.
    static func decode(_ spec: TableSpec, _ row: Fields) -> Fields {
        var out: Fields = [:]
        for (key, raw) in row where !key.hasPrefix("$") && !(raw is NSNull) {
            if spec.json.contains(key), let text = raw as? String {
                if let data = text.data(using: .utf8), let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
                   !(value is NSNull) {
                    out[key] = value
                }
            } else {
                out[key] = raw
            }
        }
        if spec === Specs.users {
            let sesiones = out.removeValue(forKey: "enfoqueSesiones") ?? 0
            let minutos = out.removeValue(forKey: "enfoqueMinutos") ?? 0
            out["enfoque"] = ["sesiones": sesiones, "minutos": minutos] as Fields
        }
        out["createdAt"] = createdAt(row)
        if spec === Specs.participants { out["joinedAt"] = out["createdAt"] }
        return out
    }

    static func createdAt(_ row: Fields) -> Timestamp {
        let raw = row["$createdAt"] as? String ?? ""
        return Timestamp(date: isoFractional.date(from: raw) ?? isoPlain.date(from: raw) ?? Date())
    }

    /// Mapa de la app → columnas de la tabla (descarta lo que no tiene columna, como createdAt).
    static func encode(_ spec: TableSpec, _ data: Fields) -> Fields {
        var source = data
        if spec === Specs.users, let enfoque = source.removeValue(forKey: "enfoque") as? Fields {
            source["enfoqueSesiones"] = int64(enfoque["sesiones"])
            source["enfoqueMinutos"] = int64(enfoque["minutos"])
        }
        var out: Fields = [:]
        for (key, value) in source where spec.columns.contains(key) {
            if value is NSNull || value is Timestamp {
                out[key] = NSNull()
            } else if spec.json.contains(key) {
                let data = (try? JSONSerialization.data(withJSONObject: jsonSafe(value), options: [.fragmentsAllowed])) ?? Data()
                out[key] = String(data: data, encoding: .utf8) ?? ""
            } else {
                out[key] = value
            }
        }
        return out
    }
}

// MARK: - Filas en Appwrite

enum Rows {
    private static func base(_ table: String) -> String { "/tablesdb/\(AppwriteConfig.database)/tables/\(table)/rows" }
    private static func rowPath(_ target: DocTarget) -> String { "\(base(target.spec.name))/\(encodePath(target.rowId))" }

    static func get(_ target: DocTarget) async throws -> Fields? {
        do { return try await Http.get(rowPath(target)) } catch let e as AppwriteError where e.code == 404 { return nil }
    }

    static func getBlocking(_ target: DocTarget) throws -> Fields? {
        do { return try Http.getBlocking(rowPath(target)) } catch let e as AppwriteError where e.code == 404 { return nil }
    }

    static func list(_ table: String, _ queries: [String]) async throws -> Fields {
        let params = queries.map { "queries%5B%5D=\(encodePath($0))" }.joined(separator: "&")
        return try await Http.get(base(table) + (params.isEmpty ? "" : "?\(params)"))
    }

    static func create(_ target: DocTarget, _ columns: Fields, _ permissions: [String]) async throws {
        try await Http.post(base(target.spec.name), ["rowId": target.rowId, "data": columns, "permissions": permissions])
    }

    static func update(_ target: DocTarget, _ columns: Fields) async throws {
        guard !columns.isEmpty else { return }
        try await Http.patch(rowPath(target), ["data": columns])
    }

    static func delete(_ target: DocTarget) async throws {
        do { try await Http.delete(rowPath(target)) } catch let e as AppwriteError where e.code == 404 {}
    }
}

/// Escrituras estilo Firestore sobre filas de Appwrite.
enum Writes {
    private static var me: String? { Auth.auth().currentUser?.uid }

    static func set(_ path: String, _ data: Fields, merge: Bool) async throws {
        let target = try Paths.doc(path)
        if let existing = try await Rows.get(target) {
            let before = Codec.decode(target.spec, existing)
            var after = before
            if merge { mergeInto(&after, data) } else { applyFields(&after, data, dotted: false) }
            try await writeDiff(target, before, after)
        } else {
            var fresh: Fields = [:]
            applyFields(&fresh, data, dotted: false)
            var columns = Codec.encode(target.spec, fresh)
            for (k, v) in target.fixed where target.spec.columns.contains(k) { columns[k] = v }
            do {
                try await Rows.create(target, columns, Paths.permissions(target, columns, me: me))
            } catch let e as AppwriteError where e.code == 409 {
                // Otra escritura la creó primero: se actualiza.
                try await Rows.update(target, columns.filter { !target.spec.counters.contains($0.key) })
            }
        }
        Hub.shared.changed(target.spec.name)
    }

    static func update(_ path: String, _ fields: Fields) async throws {
        let target = try Paths.doc(path)
        guard let existing = try await Rows.get(target) else {
            throw NSError(domain: "FIRFirestoreErrorDomain", code: 5, userInfo: [NSLocalizedDescriptionKey: "No existe el documento \(path)"])
        }
        let before = Codec.decode(target.spec, existing)
        var after = before
        applyFields(&after, fields, dotted: true)
        try await writeDiff(target, before, after)
        Hub.shared.changed(target.spec.name)
    }

    static func delete(_ path: String) async throws {
        let target = try Paths.doc(path)
        try await Rows.delete(target)
        Hub.shared.changed(target.spec.name)
    }

    /// Solo manda las columnas que cambiaron (los contadores los cuenta el servidor).
    private static func writeDiff(_ target: DocTarget, _ before: Fields, _ after: Fields) async throws {
        let old = Codec.encode(target.spec, before)
        let new = Codec.encode(target.spec, after)
        var changed: Fields = [:]
        for col in target.spec.columns where !target.spec.counters.contains(col) {
            if let value = new[col] {
                if !same(value, old[col]) { changed[col] = value }
            } else if let previous = old[col], !(previous is NSNull) {
                changed[col] = NSNull()
            }
        }
        try await Rows.update(target, changed)
    }
}

// MARK: - Escuchas en tiempo real

/// Quién escucha cada tabla; cualquier cambio (local o por Realtime) vuelve a consultar.
final class Hub {
    static let shared = Hub()
    private let lock = NSLock()
    private var listeners: [String: [UUID: () -> Void]] = [:]

    func register(_ table: String, _ refresh: @escaping () -> Void) -> ListenerRegistration {
        let id = UUID()
        lock.lock()
        listeners[table, default: [:]][id] = refresh
        lock.unlock()
        RealtimeSocket.shared.watch(table)
        refresh()
        return Registration { [weak self] in
            guard let self else { return }
            self.lock.lock()
            self.listeners[table]?[id] = nil
            self.lock.unlock()
        }
    }

    func changed(_ table: String) {
        lock.lock()
        let list = listeners[table].map { Array($0.values) } ?? []
        lock.unlock()
        list.forEach { $0() }
    }

    /// Tras iniciar o cerrar sesión: todo vuelve a consultarse con los permisos nuevos.
    func refreshAll() {
        lock.lock()
        let list = listeners.values.flatMap { $0.values }
        lock.unlock()
        list.forEach { $0() }
    }
}

/// Corre la consulta poco después del último cambio (varios eventos seguidos = una consulta).
private final class Debounced {
    private let queue = DispatchQueue(label: "lockedin.debounce")
    private var item: DispatchWorkItem?
    private let run: () async -> Void

    init(_ run: @escaping () async -> Void) { self.run = run }

    func trigger() {
        queue.async {
            self.item?.cancel()
            let work = DispatchWorkItem { [run = self.run] in Task { await run() } }
            self.item = work
            self.queue.asyncAfter(deadline: .now() + 0.15, execute: work)
        }
    }
}

/// Estado de una escucha (solo se toca en el hilo principal).
private final class ListenState {
    var active = true
    var last: String?
}

// MARK: - API estilo Firestore

final class Firestore {
    private static let instance = Firestore()
    static func firestore() -> Firestore { instance }

    func collection(_ path: String) -> CollectionReference { CollectionReference(path) }
    func batch() -> WriteBatch { WriteBatch() }
}

class DocumentSnapshot {
    let documentID: String
    let reference: DocumentReference
    fileprivate let values: Fields?

    init(_ id: String, _ reference: DocumentReference, _ values: Fields?) {
        documentID = id
        self.reference = reference
        self.values = values
    }

    var exists: Bool { values != nil }
    func data() -> Fields? { values }
    func data(with behavior: ServerTimestampBehavior) -> Fields? { values }

    func get(_ field: String) -> Any? {
        var node: Any? = values
        for part in field.components(separatedBy: ".") { node = (node as? Fields)?[part] }
        return node
    }
}

/// Documento que viene de una consulta: siempre existe.
final class QueryDocumentSnapshot: DocumentSnapshot {
    override func data() -> Fields { values ?? [:] }
    override func data(with behavior: ServerTimestampBehavior) -> Fields { values ?? [:] }
}

final class QuerySnapshot {
    let documents: [QueryDocumentSnapshot]
    init(_ documents: [QueryDocumentSnapshot]) { self.documents = documents }
    var count: Int { documents.count }
    var isEmpty: Bool { documents.isEmpty }
}

final class AggregateQuerySnapshot {
    let count: NSNumber
    init(_ count: Int) { self.count = NSNumber(value: count) }
}

final class AggregateQuery {
    private let query: Query
    init(_ query: Query) { self.query = query }

    func getAggregation(source: AggregateSource) async throws -> AggregateQuerySnapshot {
        try await firestoreCall {
            let total = try await query.countRows()
            return AggregateQuerySnapshot(total)
        }
    }
}

private enum Filter {
    case equal(String, Any)
    case arrayContains(String, Any)
}

class Query {
    let path: String
    private let filters: [Filter]
    private let orders: [(String, Bool)]
    private let max: Int?

    fileprivate init(_ path: String, _ filters: [Filter] = [], _ orders: [(String, Bool)] = [], _ max: Int? = nil) {
        self.path = path
        self.filters = filters
        self.orders = orders
        self.max = max
    }

    func whereField(_ field: String, isEqualTo value: Any) -> Query { Query(path, filters + [.equal(field, value)], orders, max) }
    func whereField(_ field: String, arrayContains value: Any) -> Query { Query(path, filters + [.arrayContains(field, value)], orders, max) }
    func order(by field: String, descending: Bool = false) -> Query { Query(path, filters, orders + [(field, descending)], max) }
    func limit(to n: Int) -> Query { Query(path, filters, orders, n) }
    var count: AggregateQuery { AggregateQuery(self) }

    private func column(_ field: String) -> String { field == "createdAt" || field == "joinedAt" ? "$createdAt" : field }

    private func queries(_ target: CollectionTarget, limit: Int) -> [String] {
        var list: [String] = target.filters.map { AQuery.equal($0.key, $0.value) }
        for filter in filters {
            switch filter {
            case let .equal(field, value): list.append(AQuery.equal(column(field), value))
            case let .arrayContains(field, value): list.append(AQuery.contains(column(field), value))
            }
        }
        for (field, descending) in orders { list.append(descending ? AQuery.orderDesc(column(field)) : AQuery.orderAsc(column(field))) }
        list.append(AQuery.limit(limit))
        return list
    }

    fileprivate func run() async throws -> [QueryDocumentSnapshot] {
        let target = try Paths.collection(path)
        let result = try await Rows.list(target.spec.name, queries(target, limit: Swift.min(Swift.max(max ?? 500, 1), 5000)))
        let rows = result["rows"] as? [Fields] ?? []
        return rows.map { row in
            var id = target.idOf(row)
            if id.isEmpty { id = row["$id"] as? String ?? "" }
            var data = Codec.decode(target.spec, row)
            // Firestore guardaba uid en likes, follows y bloqueados: es el mismo ID del documento.
            if data["uid"] == nil { data["uid"] = id }
            return QueryDocumentSnapshot(id, DocumentReference("\(path)/\(id)"), data)
        }
    }

    fileprivate func countRows() async throws -> Int {
        let target = try Paths.collection(path)
        let result = try await Rows.list(target.spec.name, queries(target, limit: 1))
        return (result["total"] as? NSNumber)?.intValue ?? 0
    }

    func getDocuments() async throws -> QuerySnapshot {
        try await firestoreCall {
            let docs = try await run()
            return QuerySnapshot(docs)
        }
    }

    func addSnapshotListener(_ listener: @escaping (QuerySnapshot?, Error?) -> Void) -> ListenerRegistration {
        guard let table = try? Paths.collection(path).spec.name else {
            let error = firestoreError(AppError("Ruta sin tabla en Appwrite: \(path)"))
            DispatchQueue.main.async { listener(nil, error) }
            return Registration {}
        }
        let state = ListenState()
        let debounced = Debounced { [self] in
            do {
                let docs = try await run()
                let key = signature(docs.map { [$0.reference.path, $0.data()] as [Any] })
                DispatchQueue.main.async {
                    guard state.active, state.last != key else { return }
                    state.last = key
                    listener(QuerySnapshot(docs), nil)
                }
            } catch {
                let translated = firestoreError(error)
                DispatchQueue.main.async { if state.active { listener(nil, translated) } }
            }
        }
        let registration = Hub.shared.register(table) { debounced.trigger() }
        return Registration {
            if Thread.isMainThread { state.active = false } else { DispatchQueue.main.async { state.active = false } }
            registration.remove()
        }
    }
}

final class CollectionReference: Query {
    init(_ path: String) { super.init(path) }

    var collectionID: String { path.components(separatedBy: "/").last ?? path }

    func document() -> DocumentReference { DocumentReference("\(path)/\(Self.newId())") }
    func document(_ id: String) -> DocumentReference { DocumentReference("\(path)/\(id)") }

    @discardableResult
    func addDocument(data: Fields) async throws -> DocumentReference {
        let ref = document()
        try await ref.setData(data)
        return ref
    }

    private static func newId() -> String {
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        return String((0..<20).map { _ in chars.randomElement()! })
    }
}

final class DocumentReference: Hashable {
    let path: String
    init(_ path: String) { self.path = path }

    var documentID: String { path.components(separatedBy: "/").last ?? path }

    func collection(_ name: String) -> CollectionReference { CollectionReference("\(path)/\(name)") }

    fileprivate func snapshot() async throws -> DocumentSnapshot {
        let target = try Paths.doc(path)
        let row = try await Rows.get(target)
        return DocumentSnapshot(documentID, self, row.map { Codec.decode(target.spec, $0) })
    }

    fileprivate func snapshotBlocking() throws -> DocumentSnapshot {
        let target = try Paths.doc(path)
        let row = try Rows.getBlocking(target)
        return DocumentSnapshot(documentID, self, row.map { Codec.decode(target.spec, $0) })
    }

    func getDocument() async throws -> DocumentSnapshot {
        try await firestoreCall { try await snapshot() }
    }

    func setData(_ data: Fields) async throws {
        try await firestoreCall { try await Writes.set(path, data, merge: false) }
    }

    func setData(_ data: Fields, merge: Bool) async throws {
        try await firestoreCall { try await Writes.set(path, data, merge: merge) }
    }

    func updateData(_ fields: Fields) async throws {
        try await firestoreCall { try await Writes.update(path, fields) }
    }

    func delete() async throws {
        try await firestoreCall { try await Writes.delete(path) }
    }

    func addSnapshotListener(_ listener: @escaping (DocumentSnapshot?, Error?) -> Void) -> ListenerRegistration {
        guard let table = try? Paths.doc(path).spec.name else {
            let error = firestoreError(AppError("Ruta sin tabla en Appwrite: \(path)"))
            DispatchQueue.main.async { listener(nil, error) }
            return Registration {}
        }
        let state = ListenState()
        let debounced = Debounced { [self] in
            do {
                let snap = try await snapshot()
                let key = snap.exists ? signature(snap.data()) : "∅"
                DispatchQueue.main.async {
                    guard state.active, state.last != key else { return }
                    state.last = key
                    listener(snap, nil)
                }
            } catch {
                let translated = firestoreError(error)
                DispatchQueue.main.async { if state.active { listener(nil, translated) } }
            }
        }
        let registration = Hub.shared.register(table) { debounced.trigger() }
        return Registration {
            if Thread.isMainThread { state.active = false } else { DispatchQueue.main.async { state.active = false } }
            registration.remove()
        }
    }

    static func == (a: DocumentReference, b: DocumentReference) -> Bool { a.path == b.path }
    func hash(into hasher: inout Hasher) { hasher.combine(path) }
}

/// Escrituras agrupadas; se aplican en orden al hacer commit().
final class WriteBatch {
    private var ops: [() async throws -> Void] = []

    @discardableResult
    func setData(_ data: Fields, forDocument ref: DocumentReference) -> WriteBatch {
        ops.append { try await Writes.set(ref.path, data, merge: false) }
        return self
    }

    @discardableResult
    func setData(_ data: Fields, forDocument ref: DocumentReference, merge: Bool) -> WriteBatch {
        ops.append { try await Writes.set(ref.path, data, merge: merge) }
        return self
    }

    @discardableResult
    func updateData(_ fields: Fields, forDocument ref: DocumentReference) -> WriteBatch {
        ops.append { try await Writes.update(ref.path, fields) }
        return self
    }

    @discardableResult
    func deleteDocument(_ ref: DocumentReference) -> WriteBatch {
        ops.append { try await Writes.delete(ref.path) }
        return self
    }

    func commit() async throws {
        let pending = ops
        try await firestoreCall {
            for op in pending { try await op() }
        }
    }
}

/// Dentro de Db.transaction: las lecturas van a la red al momento; las escrituras se aplican
/// en orden al final.
final class Transaction {
    private let lock = NSLock()
    private var ops: [() async throws -> Void] = []

    func getDocument(_ ref: DocumentReference) throws -> DocumentSnapshot {
        do { return try ref.snapshotBlocking() } catch { throw firestoreError(error) }
    }

    private func add(_ op: @escaping () async throws -> Void) {
        lock.lock()
        ops.append(op)
        lock.unlock()
    }

    @discardableResult
    func setData(_ data: Fields, forDocument ref: DocumentReference) -> Transaction {
        add { try await Writes.set(ref.path, data, merge: false) }
        return self
    }

    @discardableResult
    func setData(_ data: Fields, forDocument ref: DocumentReference, merge: Bool) -> Transaction {
        add { try await Writes.set(ref.path, data, merge: merge) }
        return self
    }

    @discardableResult
    func updateData(_ fields: Fields, forDocument ref: DocumentReference) -> Transaction {
        add { try await Writes.update(ref.path, fields) }
        return self
    }

    @discardableResult
    func deleteDocument(_ ref: DocumentReference) -> Transaction {
        add { try await Writes.delete(ref.path) }
        return self
    }

    func commit() async throws {
        lock.lock()
        let pending = ops
        lock.unlock()
        try await firestoreCall {
            for op in pending { try await op() }
        }
    }
}
