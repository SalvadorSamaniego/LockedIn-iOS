# Locked In — iOS (Swift + SwiftUI)

Port nativo de la app Expo (rama `feature-perfiles-publicos`) con el **diseño nuevo** aprobado en el canvas
(perfil con rueda de ejes, dock flotante redondeado, tarjetas de logro con reacciones propias).
Usa el **mismo proyecto de Firebase** (Auth email/contraseña, Firestore y Storage) y las **mismas reglas**,
así que convive con la versión Expo y la de Android sobre los mismos datos.

> ⚠️ Este código **no se ha compilado**: se escribió en un entorno Linux sin Xcode. Se revisó la sintaxis
> de todos los archivos con tree-sitter-swift, pero la primera compilación en Xcode puede marcar algún
> error de tipos menor. Mándame el error y lo corrijo.

## Requisitos

- Mac con **Xcode 15** o más nuevo (iOS 16 mínimo).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`.

## Configuración

1. Firebase Console → Configuración del proyecto → **Agregar app iOS** con el bundle `com.lockedin.app`.
2. Copia `Config/Secrets.example.xcconfig` a `Config/Secrets.xcconfig` y llena los valores de esa app iOS
   (API key, Google App ID, sender ID, project ID y bucket). Es el equivalente al `.env` de Expo; está en `.gitignore`.
   No hace falta `GoogleService-Info.plist`: Firebase se inicializa a mano en `DB/Firebase.swift`.
3. En la carpeta del proyecto:
   ```bash
   xcodegen
   open LockedIn.xcodeproj
   ```
4. Xcode descarga el Firebase iOS SDK por Swift Package Manager. Elige tu equipo en *Signing & Capabilities*
   y corre en un simulador o iPhone.

## Arquitectura (la misma de Avante)

| Avante (Go)              | Locked In iOS                         | Qué hace |
|--------------------------|---------------------------------------|----------|
| `main.go`                | `App/LockedInApp.swift`               | Arranque: conecta Firebase, sesión, deep links y recordatorios |
| `db/db.go`               | `DB/Firebase.swift`                   | Conexión global (`Db`), transacciones, `Listeners` y helpers de lectura |
| `auth/session.go`        | `Auth/Session.swift`                  | Sesión: usuario, perfil, seguidos, bloqueados, notificaciones sin leer |
| `models/*.go`            | `Models/*.swift`                      | Entidades y acceso a datos (`Users`, `Posts`, `Challenges`, `Goals`, `Notifications`, `Moderation`, `Account`, `Communities`) |
| `storage/`               | `Storage/PhotoStorage.swift`          | Fotos de logros en Firebase Storage (compresión a 1600 px) |
| `reminders/scheduler.go` | `Reminders/Reminders.swift`           | Recordatorio diario con notificaciones locales |
| `handlers/*.go`          | `Handlers/*.swift`                    | `ObservableObject` por pantalla: conectan models con las vistas |
| `templates/` + `static/` | `Templates/`                          | Tema, componentes, navegación y pantallas SwiftUI |

Equivalencias con el código Expo:

- `context/AuthContext.tsx` → `Auth/Session.swift` (estado) + `Models/Users.swift` (escrituras).
- `lib/*.ts` → `Models/*.swift`, mismas funciones y transacciones.
- `use-moderation`, `use-liked-posts`, `useCheckIn` → `Handlers/SharedHandlers.swift` y `Handlers/ChallengesHandlers.swift`.
- `src/app/*` (Expo Router) → `Templates/Navigation.swift` (`Router`, `Route`, dock) + `Templates/Screens/`.
- `constants/brand.ts` → `Templates/Theme.swift` + `Models/Axes.swift`.

## Pantallas

| Archivo | Pantallas |
|---------|-----------|
| `AuthScreens.swift` | Login, Registro, Bienvenida (propósito, ejes, comunidades) |
| `HomeScreens.swift` | Inicio, Detalle de logro, Notificaciones |
| `ExploreScreens.swift` | Explorar (Comunidades, Personas, Trending) y Feed de comunidad |
| `PublishScreen.swift` | Publicar logro |
| `ProgressScreens.swift` | Avances (Metas, Retos, 6 Ejes), Nueva meta, Crear reto, Registrar avance, Detalle de reto |
| `ProfileScreens.swift` | Mi perfil (con edición), Perfil público, Ajustes |
| `Components/Overlays.swift` | Menú Crear, menús de moderación, Compartir logro (imagen o texto) |

## Diferencias con la versión Expo

- **Recorte de foto 4:3**: `PhotosPicker` no recorta; la foto se reduce a 1600 px y se sube como JPEG.
- **Splash animado**: fondo negro del tema en vez de la animación.
- **Invitar a un reto**: el enlace es `lockedin://reto/{id}` y abre directo el detalle del reto.
- **Mensajes** (ícono de avión en Inicio): igual que en Expo, muestra el aviso de "próximamente".
