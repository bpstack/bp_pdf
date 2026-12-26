# Roadmap técnico — Limitaciones conocidas y trabajo futuro

Estado honesto del proyecto: qué está pendiente y por qué. No hay bugs activos
conocidos a fecha de hoy.

---

## Limitaciones conocidas

- **Firma de distribución:** los binarios se distribuyen sin certificado de pago.
  - Windows: el `.exe` mostrará el aviso de SmartScreen ("editor desconocido").
  - Android: el APK usa la clave de depuración de Flutter. Para subir a Google
    Play hay que crear un keystore propio y configurar la firma en
    `android/app/build.gradle.kts`.

---

## Trabajo futuro

- **Enlaces de descarga:** enlazar el Release `v1.0.0` (Windows, Android y
  Linux) desde el README y desde el portfolio, junto con el repo y las capturas.

- **Más cobertura de tests:** `test/app/`, `test/core/` y `test/services/` ya
  tienen tests unitarios (Result, FontRegistry, AppTheme). Añadir tests de
  integración y de widgets para las features principales a medida que el
  proyecto crezca.

- **Empaquetado Linux más robusto:** ofrecer un AppImage o `.deb`/Flatpak
  (incluyen dependencias) en lugar de solo un tar.gz portable.

---

## Automatización futura (GitHub Actions)

> CI en cada push (`flutter analyze` + `flutter test`) ya está en marcha
> (`.github/workflows/ci.yml`). Pendiente solo lo siguiente.

- **Release automático al crear un tag** — compilar APK + ZIP Windows y subirlos
  a GitHub Releases solos. Útil cuando los releases sean frecuentes (más de uno
  al mes); con releases ocasionales, hacerlo a mano es perfectamente válido.

  > El build de Windows tarda ~15-20 min en los servidores de GitHub. Dispararlo
  > solo en tags, no en cada push.
