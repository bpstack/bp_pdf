# BP PDF — Instrucciones de build

> Aplicación Flutter local-first para anotar PDFs.  
> Plataformas: **Windows** · **Android** · **Linux**

---

## Prerequisitos comunes

- **Flutter estable** ≥ 3.44 con **Dart** ≥ 3.12  
  Instalar en una ruta sin espacios ni permisos de administrador (p. ej. `C:\src\flutter`) y añadir su `bin` al PATH de usuario.
- Verificar: `flutter doctor`

---

## Windows (escritorio)

### Requisitos adicionales
| Componente | Versión mínima | Notas |
|---|---|---|
| Visual Studio Build Tools 2022 | 17.x | Workload **"Desktop development with C++"** |
| Modo Desarrollador de Windows | — | Necesario para symlinks en el build (R3) |

Activar Modo Desarrollador: *Configuración → Sistema → Para desarrolladores → Activar*.

### Build debug (desarrollo)
```powershell
flutter run -d windows
```

### Build release
```powershell
flutter build windows --release
```
El instalable queda en `build\windows\x64\runner\Release\`.

---

## Android

### Requisitos adicionales
| Componente | Notas |
|---|---|
| Android Studio (o solo SDK) | Instalar desde https://developer.android.com/studio |
| Android SDK Build-Tools | `flutter doctor --android-licenses` para aceptar licencias |
| Dispositivo físico o emulador | API 21+ (Android 5.0) recomendado API 33+ |

### Build debug
```bash
flutter run -d <device-id>
```

### Build release (APK)
```bash
flutter build apk --release
# APK en build/app/outputs/flutter-apk/app-release.apk
```

### Build release (App Bundle para Play Store)
```bash
flutter build appbundle --release
# AAB en build/app/outputs/bundle/release/app-release.aab
```

---

## Linux

### Requisitos (Ubuntu / Debian)
```bash
sudo apt-get install clang cmake ninja-build pkg-config libgtk-3-dev
```

> ⚠️ **Compilar sobre un sistema de archivos nativo Linux (ext4), NO sobre una
> partición NTFS montada** (p. ej. una unidad Windows en un equipo dual-boot). El
> build de pdfium (FFI) usa symlinks y permisos POSIX que fallan en NTFS. Si el
> proyecto está en una partición Windows, cópialo a `~/` (o cualquier ruta ext4)
> antes de compilar.

> ℹ️ **Portales del SO:** el selector de archivos (`file_selector`) usa los
> portales de escritorio. Si el diálogo de abrir/guardar no aparece, instala
> `xdg-desktop-portal` (y un backend, p. ej. `xdg-desktop-portal-gtk`).

En **WSL** (build desde Windows): instalar Flutter propio dentro de WSL con los paquetes anteriores.

### Build debug
```bash
flutter run -d linux
```

### Build release
```bash
flutter build linux --release
# Binario en build/linux/x64/release/bundle/
```

---

## Paquetes para publicar

Salen con el número de versión de `pubspec.yaml`:

| Paquete | Cómo se genera |
|---|---|
| Windows: instalador y `.zip` | Workflow **Packages** de GitHub Actions |
| Linux: `.deb` y `.tar.gz` | Workflow **Packages**, o `bash packaging/linux/build_deb.sh` tras el build release |
| Android: `.apk` | `flutter build apk --release` **en local**, con la clave de firma |

El workflow deja los paquetes como artefactos y no publica nada. El APK no se
compila ahí: tiene que ir firmado con la misma clave que la v1.0.0 o los usuarios
no podrían actualizar.

---

## Generar código (freezed / json_serializable)

Necesario tras modificar entidades de dominio (`annotation.dart`, `page_rect.dart`, `pdf_point.dart`):

```bash
dart run build_runner build
```

---

## Tests

```bash
dart run tool/verify.dart   # todo lo que exige la CI, compilación incluida
flutter test          # todos los tests
flutter analyze       # análisis estático (debe dar 0 issues)
```
