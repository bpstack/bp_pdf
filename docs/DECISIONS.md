# Decisiones

Por qué el proyecto es como es. Una decisión que cambia no se edita: se añade
otra que la revisa y se marca la anterior.

---

## ADR-001 — El nivel de seguridad del proyecto es L1

- **Status:** ✅ accepted (2026-12-26)
- **Decision:** BP PDF se revisa con el nivel de seguridad L1, el básico.
- **Reason:** la app no tiene login ni cuentas, no trata datos personales ni
  dinero y no tiene backend propio, y no hay nada previsto que lo cambie.

## ADR-002 — «Recientes» guarda la ruta del PDF, no una copia

- **Status:** ✅ accepted (2026-12-26)
- **Decision:** «Proyectos guardados» pasa a ser «Recientes». En escritorio cada
  entrada guarda la ruta del original, la del PDF anotado y las anotaciones, en
  la carpeta de datos de la app. En Android se sigue copiando el PDF.
- **Reason:** los proyectos se guardaban en `Documentos`, que puede estar dentro
  de una carpeta sincronizada y no poder leerse si el servicio está cerrado.
  Además, lo guardado con «Guardar» no aparecía en la lista. En Android el
  selector no da una ruta a la que volver.
- **Rejected:** seguir copiando el original. Sobrevive a que el usuario lo mueva
  o lo borre, pero duplica cada archivo; ahora ese caso se avisa en la lista.

## ADR-003 — Windows se distribuirá por Microsoft Store

- **Status:** ✅ accepted (2026-12-28) · ⏸️ sin fecha
- **Decision:** la vía elegida para evitar el aviso de SmartScreen es Microsoft
  Store, con un paquete MSIX que firma Microsoft. Hasta entonces, el instalador y
  el `.zip` se publican en GitHub sin firmar.
- **Reason:** lo que se instala desde la Store
  [nunca muestra ese aviso](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation),
  y la firma es gratuita.
- **Rejected:** comprar un certificado OV o EV. Ninguno quita el aviso al momento:
  hay que acumular reputación
  ([comparativa](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options)).

## ADR-004 — La publicación en Google Play se aplaza

- **Status:** ✅ accepted (2026-12-28)
- **Decision:** el APK se sigue distribuyendo desde GitHub Releases.
- **Reason:** ahora se da prioridad a Windows. Se revisará cuando Google extienda
  la [verificación de desarrolladores](https://developer.android.com/developer-verification/guides)
  a todos los países, prevista para 2027.
