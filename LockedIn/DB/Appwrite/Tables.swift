import Foundation

/*
 * Cómo se traducen las rutas estilo Firestore que usan los models a las tablas de Appwrite
 * (lo mismo que en Android, db/remote/Tables.kt).
 *
 *   users/{uid}                         → users (fila = uid)
 *   profiles/{uid}                      → profiles (fila = uid)
 *   posts/{id}, challenges/{id}, reports/{id}
 *   users/{uid}/axisEntries|pointEvents|goals|notifications|challenges/{id}
 *                                       → axisEntries | pointEvents | goals | notifications | userChallenges
 *   users/{uid}/blocked/{target}        → blocked (userId, targetId)
 *   users/{uid}/following/{target}      → follows (followerId = uid, followingId = target)
 *   users/{uid}/followers/{follower}    → follows (followerId = follower, followingId = uid)  ← misma fila
 *   posts/{id}/comments/{id}            → comments
 *   posts/{id}/likes/{uid}              → likes (postId, userId)
 *   challenges/{id}/participants/{uid}  → participants (challengeId, uid)
 *
 * Las subcolecciones usan como ID de fila un hash de su ruta (Appwrite no tiene subcolecciones y
 * sus IDs se repetirían entre usuarios). El ID original se guarda en la columna `docId` o se
 * deduce de las columnas (targetId, followingId, userId, uid).
 */

final class TableSpec {
    let name: String
    let columns: Set<String>
    /// Mapas o listas de mapas que se guardan como texto JSON.
    let json: Set<String>
    /// Contadores que mantiene la función `contadores` (no se escriben desde la app al actualizar).
    let counters: Set<String>

    init(_ name: String, _ columns: Set<String>, json: Set<String> = [], counters: Set<String> = []) {
        self.name = name
        self.columns = columns
        self.json = json
        self.counters = counters
    }
}

enum Specs {
    static let users = TableSpec(
        "users",
        [
            "nombre", "email", "bio", "proposito", "photoURL", "racha", "rachaMax", "puntos", "ultimoDiaActivo",
            "comodinSemana", "retoDelDia", "pausaMes", "ejesFoco", "comunidades", "bienvenidaCompletada",
            "enfoqueSesiones", "enfoqueMinutos", "ejes", "recordatorio", "pausa", "autoevaluacion", "habitos", "habitosHoy", "avatarColor",
        ],
        json: ["ejes", "recordatorio", "pausa", "autoevaluacion", "habitos", "habitosHoy"]
    )
    static let profiles = TableSpec(
        "profiles",
        ["nombre", "bio", "proposito", "photoURL", "racha", "rachaMax", "puntos", "ultimoDiaActivo", "comodinSemana", "comunidades", "ejes", "avatarColor"],
        json: ["ejes"]
    )
    static let axisEntries = TableSpec("axisEntries", ["userId", "eje", "descripcion", "incremento", "docId"])
    static let pointEvents = TableSpec("pointEvents", ["userId", "puntos", "motivo", "postId", "docId"])
    static let blocked = TableSpec("blocked", ["userId", "targetId", "nombre"])
    static let follows = TableSpec("follows", ["followerId", "followingId", "nombre", "photoURL"])
    static let goals = TableSpec("goals", ["userId", "name", "axis", "deadline", "visibility", "steps", "docId"], json: ["steps"])
    static let userChallenges = TableSpec(
        "userChallenges",
        [
            "userId", "challengeId", "name", "hashtag", "axis", "description", "durationDays",
            "checkIns", "lastCheckIn", "racha", "visibility", "shared", "docId",
        ]
    )
    static let challenges = TableSpec(
        "challenges",
        ["name", "hashtag", "axis", "description", "durationDays", "creatorUid", "creatorName", "participantCount"],
        counters: ["participantCount"]
    )
    static let participants = TableSpec("participants", ["challengeId", "uid", "nombre", "photoURL", "checkIns", "lastCheckIn", "racha"])
    static let posts = TableSpec(
        "posts",
        ["authorUid", "authorName", "authorPhotoURL", "text", "eje", "stat", "imageUrl", "visibility", "comunidad", "likes", "comments"],
        counters: ["likes", "comments"]
    )
    static let comments = TableSpec("comments", ["postId", "authorUid", "authorName", "authorPhotoURL", "text", "docId"])
    static let likes = TableSpec("likes", ["postId", "userId"])
    static let notifications = TableSpec(
        "notifications",
        ["userId", "type", "fromUid", "fromName", "fromPhotoURL", "postId", "challengeId", "preview", "read", "docId"]
    )
    static let reports = TableSpec("reports", ["type", "targetUid", "postId", "commentId", "reason", "preview", "reporterUid", "status"])

    static let topLevel: [String: TableSpec] = [
        "users": users, "profiles": profiles, "posts": posts, "challenges": challenges, "reports": reports,
    ]

    /// Subcolecciones de users/{uid} que guardan su ID en `docId`.
    static let userOwned: [String: TableSpec] = [
        "axisEntries": axisEntries, "pointEvents": pointEvents, "goals": goals,
        "notifications": notifications, "challenges": userChallenges,
    ]
}

/// Una colección estilo Firestore ya traducida a su tabla.
struct CollectionTarget {
    let path: String
    let spec: TableSpec
    /// Filtros implícitos de la ruta (p. ej. userId = uid).
    let filters: [String: String]
    /// ID estilo Firestore de una fila (recibe la fila tal cual llega de Appwrite).
    let idOf: (Fields) -> String
    /// Fila destino para un documento de esta colección.
    let doc: (String) -> DocTarget
}

/// Un documento estilo Firestore ya traducido a su fila.
struct DocTarget {
    let path: String
    let spec: TableSpec
    let rowId: String
    let docId: String
    /// Columnas que fija la ruta (dueño, padre, ID original).
    let fixed: Fields
}

enum Paths {
    static func collection(_ path: String) throws -> CollectionTarget {
        let s = path.components(separatedBy: "/")
        if s.count == 1 {
            guard let spec = Specs.topLevel[s[0]] else { throw unknown(path) }
            return CollectionTarget(path: path, spec: spec, filters: [:], idOf: { $0["$id"] as? String ?? "" }) { id in
                DocTarget(path: "\(path)/\(id)", spec: spec, rowId: isValidId(id) ? id : hashId("\(path)/\(id)"), docId: id, fixed: [:])
            }
        }
        guard s.count == 3 else { throw unknown(path) }
        let parent = s[0], parentId = s[1], sub = s[2]

        if parent == "users", let spec = Specs.userOwned[sub] {
            return CollectionTarget(path: path, spec: spec, filters: ["userId": parentId], idOf: { $0["docId"] as? String ?? "" }) { id in
                var fixed: Fields = ["userId": parentId, "docId": id]
                if spec === Specs.userChallenges { fixed["challengeId"] = id }
                return DocTarget(path: "\(path)/\(id)", spec: spec, rowId: hashId("\(path)/\(id)"), docId: id, fixed: fixed)
            }
        }
        switch (parent, sub) {
        case ("users", "blocked"):
            return CollectionTarget(path: path, spec: Specs.blocked, filters: ["userId": parentId], idOf: { $0["targetId"] as? String ?? "" }) { id in
                DocTarget(path: "\(path)/\(id)", spec: Specs.blocked, rowId: hashId("blocked/\(parentId)/\(id)"), docId: id,
                          fixed: ["userId": parentId, "targetId": id])
            }
        case ("users", "following"):
            return CollectionTarget(path: path, spec: Specs.follows, filters: ["followerId": parentId], idOf: { $0["followingId"] as? String ?? "" }) { id in
                DocTarget(path: "\(path)/\(id)", spec: Specs.follows, rowId: hashId("follows/\(parentId)/\(id)"), docId: id,
                          fixed: ["followerId": parentId, "followingId": id])
            }
        case ("users", "followers"):
            return CollectionTarget(path: path, spec: Specs.follows, filters: ["followingId": parentId], idOf: { $0["followerId"] as? String ?? "" }) { id in
                DocTarget(path: "\(path)/\(id)", spec: Specs.follows, rowId: hashId("follows/\(id)/\(parentId)"), docId: id,
                          fixed: ["followerId": id, "followingId": parentId])
            }
        case ("posts", "comments"):
            return CollectionTarget(path: path, spec: Specs.comments, filters: ["postId": parentId], idOf: { $0["docId"] as? String ?? "" }) { id in
                DocTarget(path: "\(path)/\(id)", spec: Specs.comments, rowId: hashId("\(path)/\(id)"), docId: id,
                          fixed: ["postId": parentId, "docId": id])
            }
        case ("posts", "likes"):
            return CollectionTarget(path: path, spec: Specs.likes, filters: ["postId": parentId], idOf: { $0["userId"] as? String ?? "" }) { id in
                DocTarget(path: "\(path)/\(id)", spec: Specs.likes, rowId: hashId("likes/\(parentId)/\(id)"), docId: id,
                          fixed: ["postId": parentId, "userId": id])
            }
        case ("challenges", "participants"):
            return CollectionTarget(path: path, spec: Specs.participants, filters: ["challengeId": parentId], idOf: { $0["uid"] as? String ?? "" }) { id in
                DocTarget(path: "\(path)/\(id)", spec: Specs.participants, rowId: hashId("participants/\(parentId)/\(id)"), docId: id,
                          fixed: ["challengeId": parentId, "uid": id])
            }
        default:
            throw unknown(path)
        }
    }

    static func doc(_ path: String) throws -> DocTarget {
        guard let slash = path.lastIndex(of: "/") else { throw unknown(path) }
        return try collection(String(path[..<slash])).doc(String(path[path.index(after: slash)...]))
    }

    private static func unknown(_ path: String) -> Error { AppError("Ruta sin tabla en Appwrite: \(path)") }

    /// Permisos de una fila nueva. La lectura de cada tabla ya la da la tabla (users, profiles…);
    /// aquí va lo que depende del dueño.
    static func permissions(_ target: DocTarget, _ columns: Fields, me: String?) -> [String] {
        func col(_ name: String) -> String { columns[name] as? String ?? target.fixed[name] as? String ?? "" }
        let spec = target.spec
        if spec === Specs.users { return Perm.owner(target.docId) }
        if spec === Specs.profiles { return [Perm.update(Perm.user(target.docId)), Perm.delete(Perm.user(target.docId))] }
        if [Specs.axisEntries, Specs.pointEvents, Specs.goals, Specs.userChallenges, Specs.blocked, Specs.likes].contains(where: { $0 === spec }) {
            return Perm.owner(col("userId"))
        }
        if spec === Specs.notifications {
            let recipient = col("userId")
            var list = Perm.owner(recipient)
            if let me, me != recipient {
                list.append(Perm.update(Perm.user(me)))
                list.append(Perm.delete(Perm.user(me)))
            }
            return list
        }
        if spec === Specs.follows {
            var list = [Perm.update(Perm.user(col("followerId"))), Perm.delete(Perm.user(col("followerId")))]
            let other = Perm.delete(Perm.user(col("followingId")))
            if !list.contains(other) { list.append(other) }
            return list
        }
        if spec === Specs.participants { return [Perm.update(Perm.user(col("uid"))), Perm.delete(Perm.user(col("uid")))] }
        if spec === Specs.posts {
            let author = col("authorUid")
            // "Solo yo": solo el autor la lee. Público y Amigos: cualquiera con sesión (la app filtra Amigos).
            let read = col("visibility") == "Solo yo" ? Perm.read(Perm.user(author)) : Perm.read(Perm.users)
            return [read, Perm.update(Perm.user(author)), Perm.delete(Perm.user(author))]
        }
        if spec === Specs.comments { return [Perm.delete(Perm.user(col("authorUid")))] }
        if spec === Specs.challenges { return [Perm.update(Perm.user(col("creatorUid")))] }
        return []
    }
}
