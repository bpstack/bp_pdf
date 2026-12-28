# Roadmap técnico — Limitaciones conocidas y trabajo futuro

Estado honesto del proyecto: qué está pendiente y por qué. No hay bugs activos
conocidos a fecha de hoy.

---

## Limitaciones conocidas

- **Firma de distribución:** los binarios se distribuyen sin certificado de pago.
  - Windows: el `.exe` mostrará el aviso de SmartScreen ("editor desconocido").
    La salida es Microsoft Store, aplazada: ADR-003 de [`DECISIONS.md`](DECISIONS.md).
  - Android: el APK usa la clave de depuración de Flutter. Para subir a Google
    Play hay que crear un keystore propio y configurar la firma en
    `android/app/build.gradle.kts`.

---

## Trabajo futuro

- **Enlaces de descarga:** enlazar el último Release (Windows, Android y
  Linux) desde el README, junto con las capturas.

- **Más cobertura de tests:** `test/app/`, `test/core/` y `test/services/` ya
  tienen tests unitarios (Result, FontRegistry, AppTheme). Añadir tests de
  integración y de widgets para las features principales a medida que el
  proyecto crezca.

---

## Automatización futura (GitHub Actions)

> CI en cada push (`flutter analyze` + `flutter test`) ya está en marcha
> (`.github/workflows/ci.yml`). Pendiente solo lo siguiente.

- **Release automático al crear un tag** — el workflow **Packages** ya compila
  Windows y Linux, pero solo deja los artefactos. Para publicar solo faltaría
  compilar también el APK, que exige guardar la clave de firma en GitHub.
