import SwiftUI

/// Arte para logros sin foto: curvas del color del eje sobre negro.
struct PostArtwork: View {
    let axis: Axis
    let stat: String

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            Color(hex: 0x0B0D0A)
            Canvas { ctx, size in
                let sx = size.width / 400, sy = size.height / 220
                var hill = Path()
                hill.move(to: CGPoint(x: 0, y: 150 * sy))
                hill.addCurve(to: CGPoint(x: 147 * sx, y: 100 * sy), control1: CGPoint(x: 66 * sx, y: 136 * sy), control2: CGPoint(x: 82 * sx, y: 90 * sy))
                hill.addCurve(to: CGPoint(x: 276 * sx, y: 154 * sy), control1: CGPoint(x: 205 * sx, y: 108 * sy), control2: CGPoint(x: 221 * sx, y: 172 * sy))
                hill.addCurve(to: CGPoint(x: 400 * sx, y: 112 * sy), control1: CGPoint(x: 319 * sx, y: 141 * sy), control2: CGPoint(x: 343 * sx, y: 102 * sy))
                hill.addLine(to: CGPoint(x: 400 * sx, y: size.height))
                hill.addLine(to: CGPoint(x: 0, y: size.height))
                hill.closeSubpath()
                ctx.fill(hill, with: .color(axis.color.opacity(0.24)))

                var line = Path()
                line.move(to: CGPoint(x: 0, y: 190 * sy))
                line.addCurve(to: CGPoint(x: 164 * sx, y: 134 * sy), control1: CGPoint(x: 73 * sx, y: 160 * sy), control2: CGPoint(x: 105 * sx, y: 118 * sy))
                line.addCurve(to: CGPoint(x: 294 * sx, y: 164 * sy), control1: CGPoint(x: 220 * sx, y: 149 * sy), control2: CGPoint(x: 244 * sx, y: 184 * sy))
                line.addCurve(to: CGPoint(x: 400 * sx, y: 125 * sy), control1: CGPoint(x: 338 * sx, y: 146 * sy), control2: CGPoint(x: 366 * sx, y: 118 * sy))
                ctx.stroke(line, with: .color(axis.color.opacity(0.65)), lineWidth: 2)

                let center = CGPoint(x: 320 * sx, y: 58 * sy)
                ctx.stroke(Path(ellipseIn: CGRect(x: center.x - 38, y: center.y - 38, width: 76, height: 76)), with: .color(axis.color.opacity(0.45)))
                ctx.stroke(Path(ellipseIn: CGRect(x: center.x - 64, y: center.y - 64, width: 128, height: 128)), with: .color(axis.color.opacity(0.2)))
            }
            VStack(alignment: .leading, spacing: 4) {
                if !stat.isEmpty {
                    Text(stat).font(.display(46)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                }
                Text("Logro · \(axis.label)").font(.system(size: 11, weight: .bold)).tracking(1.3).textCase(.uppercase).foregroundStyle(axis.color)
            }
            .padding(16)
        }
        .frame(height: 200)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityHidden(true)
    }
}

/// Botón de reacción en forma de pastilla con su contador.
struct ReactionButton: View {
    let symbol: String
    let label: String
    let count: Int
    var on = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: on ? symbol + ".fill" : symbol).font(.system(size: 16, weight: .semibold))
                Text("\(count)").font(.system(size: 13, weight: .bold))
            }
            .foregroundStyle(on ? C.like : C.text)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(on ? C.like.opacity(0.14) : C.surface2, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(count)")
    }
}

/// Logro como tarjeta: autor y eje, texto, arte (o foto) y barra de reacciones con contadores.
struct PostCard: View {
    @EnvironmentObject var router: Router
    let post: FeedPost
    let liked: Bool
    let isMine: Bool
    let isFollowing: Bool
    var linkAuthor = true
    let onLike: () -> Void
    let onFollow: () -> Void
    var onMore: (() -> Void)?

    var body: some View {
        let axis = post.axis
        let community = communityById(post.comunidad)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Button { if linkAuthor { router.user(post.authorUid) } } label: {
                    HStack(spacing: 10) {
                        Avatar(name: post.user, url: post.photoURL, size: 38)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(post.user).font(.system(size: 14, weight: .bold)).foregroundStyle(C.text)
                            HStack(spacing: 5) {
                                Label(axis.label, systemImage: axis.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(axis.color)
                                Text("· \(timeAgo(post.createdAt))\(community.map { " · \($0.hashtag)" } ?? "")")
                                    .font(.system(size: 12)).foregroundStyle(C.muted).lineLimit(1)
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
                Spacer(minLength: 4)
                if !isMine {
                    Button(isFollowing ? "Siguiendo" : "Seguir", action: onFollow)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(isFollowing ? C.muted : C.accentText)
                        .padding(.horizontal, 12).frame(height: 30)
                        .overlay(Capsule().stroke(isFollowing ? C.line : C.accent))
                        .buttonStyle(.plain)
                }
                if let onMore {
                    Button(action: onMore) {
                        Image(systemName: "ellipsis").foregroundStyle(C.muted).frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Más opciones")
                }
            }

            Text(post.text).font(.system(size: 15, weight: .medium)).foregroundStyle(C.text).lineSpacing(3)

            if let url = URL(string: post.imageUrl), !post.imageUrl.isEmpty {
                ZStack(alignment: .bottomLeading) {
                    AsyncImage(url: url) { image in image.resizable().scaledToFill() } placeholder: { Color(hex: 0x101512) }
                        .frame(height: 260).frame(maxWidth: .infinity).clipped()
                    if !post.stat.isEmpty {
                        Text(post.stat).font(.display(40)).foregroundStyle(.white).shadow(radius: 8).padding(16)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                PostArtwork(axis: axis, stat: post.stat)
            }

            HStack(spacing: 6) {
                ReactionButton(symbol: "heart", label: "Me gusta", count: post.likes, on: liked, action: onLike)
                ReactionButton(symbol: "bubble.left", label: "Comentarios", count: post.comments) { router.push(.post(post.id)) }
                ShareLink(item: "\(post.user) en Locked In (\(post.eje)): \(post.text)") {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 15, weight: .semibold)).foregroundStyle(C.text)
                        .frame(width: 38, height: 38).background(C.surface2, in: Circle())
                }
                .accessibilityLabel("Compartir")
                Spacer()
                Button { router.publicar(eje: post.eje, reto: true) } label: {
                    Label("Retar", systemImage: "bolt.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 16).frame(height: 38).background(C.accent, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(C.surface, in: RoundedRectangle(cornerRadius: R.post, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: R.post, style: .continuous).stroke(C.line))
        .padding(.horizontal, 12)
    }
}
