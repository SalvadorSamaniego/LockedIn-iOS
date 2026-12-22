# Locked In — iOS (Swift + SwiftUI)

Port nativo de la app Expo (rama `feature-perfiles-publicos`) con el **diseño nuevo** aprobado en el canvas
(perfil con rueda de ejes, dock flotante redondeado, tarjetas de logro con reacciones propias).
Los datos viven en **Appwrite Cloud** (proyecto "Locked-In"), los mismos que usa la versión Android:
cuentas, tablas, fotos (bucket `fotos`) y tiempo real.

> **Capa de datos (`DB/Appwrite/`):** habla con Appwrite por REST y WebSocket con `URLSession`, sin SDK.
> Sus clases conservan la forma de las de Firebase (`Db.firestore.collection(...)`, `Timestamp`,
> `FieldValue`, `Db.auth`...), así que los models casi no cambiaron. `Tables.swift` traduce cada ruta tipo
> Firestore a una tabla de Appwrite. Los contadores (likes, comentarios, participantes) los mantiene la
> función `contadores` del servidor.

> ⚠️ Este código **no se ha compilado**: se escribió en un entorno Linux sin Xcode. Se revisó la sintaxis
> de todos los archivos con tree-sitter-swift, pero la primera compilación en Xcode puede marcar algún
> error de tipos menor. Mándame el error y lo corrijo.

## Requisitos

- Mac con **Xcode 15** o más nuevo (iOS 16 mínimo).
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`.

## Configuración

1. En la carpeta del proyecto:
   ```bash
   xcodegen
   open LockedIn.xcodeproj
   ```
2. Elige tu equipo en *Signing & Capabilities* y corre en un simulador o iPhone.

No hay llaves que configurar: el endpoint y el ID del proyecto de Appwrite están en
`DB/Appwrite/AppwriteClient.swift` (son públicos; la seguridad la dan los permisos de cada tabla).
La app iOS ya está registrada en Appwrite con el bundle `com.lockedin.app`.

## Arquitectura (la misma de Avante)

| Avante (Go)              | Locked In iOS                         | Qué hace |
|--------------------------|---------------------------------------|----------|
| `main.go`                | `App/LockedInApp.swift`               | Arranque: conecta Appwrite, sesión, deep links y recordatorios |
| `db/db.go`               | `DB/Firebase.swift`                   | Conexión global (`Db`), transacciones, `Listeners` y helpers de lectura (los datos van a `DB/Appwrite/`) |
| `auth/session.go`        | `Auth/Session.swift`                  | Sesión: usuario, perfil, seguidos, bloqueados, notificaciones sin leer |
| `models/*.go`            | `Models/*.swift`                      | Entidades y acceso a datos (`Users`, `Posts`, `Challenges`, `Goals`, `Notifications`, `Moderation`, `Account`, `Communities`) |
| `storage/`               | `Storage/PhotoStorage.swift`          | Fotos de logros en Appwrite Storage, bucket `fotos` (compresión a 1600 px) |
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
