# DECISIONS — why things are the way they are

> **What it answers:** why it is like this. · **Who reads it:** whoever doubts a
> decision, deliberately — not every session. · **How it is pruned:** it is not.

> **Appended, never rewritten.** A decision that changes **is not edited**: a
> new one is written that revises it, and the old one is marked with a pointer
> to it. Knowing something was decided, and why it changed, is worth more than
> the final version alone.
>
> The **why** lives here; the current state lives in `SESSION.md`, if the
> project has one. **Deliberately not linked:** that file is **not created with
> this one** — it is offered separately and the project may not want it — so a
> link would be born broken.

---

## ADR-001 — El nivel de seguridad del proyecto es L1

- **Status:** ✅ accepted (2026-12-26)
- **Decision:** BP PDF se revisa con el nivel de seguridad L1, declarado en la
  sección `## Security` de `AGENTS.md`.
- **Reason:** el propietario confirma que la app no tiene login ni cuentas, no
  trata datos personales ni dinero y no tiene backend propio, y que no hay nada
  previsto que lo cambie.

## ADR-002 — «Recientes» guarda la ruta del PDF, no una copia

- **Status:** ✅ accepted (2026-12-26)
- **Decision:** «Proyectos guardados» pasa a ser «Recientes». En escritorio cada
  entrada guarda la ruta del original, la del PDF anotado y las anotaciones, en
  la carpeta de datos de la app. En Android se sigue copiando el PDF. Revisa la
  decisión fija del riesgo R12 de `ROADMAP.md`.
- **Reason:** el propietario lo pidió el 2026-12-26: tenía tres proyectos en
  `Documentos`, que en su equipo está dentro de OneDrive, y con OneDrive cerrado
  no se podían leer. Además no encontraba en la lista lo que guardaba con
  «Guardar». En Android el selector no da una ruta a la que volver.
- **Rejected:** seguir copiando el original. Sobrevive a que el usuario lo mueva
  o lo borre, pero duplica cada archivo; ahora ese caso se avisa en la lista.

<!-- Guidance, copied from the harness's DECISIONS template when this file
     was created. **Nothing rewrites it**: it is not a managed block, so
     edit it freely, or delete it once the habit is yours.

  IT IS BORN `🔶 proposed`. Only the owner moves it to `✅ accepted`.
  Writing "decided" over your own conclusion is the specific failure this rule
  came from.

  STATUSES: 🔶 proposed · ✅ accepted · 🗑️ withdrawn (never accepted). An
  accepted entry is never deleted; if it stops holding, another one revises it.

  FORMAT, and it is not cosmetic — every entry opens exactly like this:

      ## ADR-0NN — Title in one line, stated as a fact

      - **Status:** 🔶 proposed (YYYY-MM-DD)
      - **Decision:** …
      - **Reason:** …
      - **Rejected:** … (only if there was a real alternative)

  NOTHING CHECKS THIS FORMAT. `Decision`, `Reason` and `Rejected` are GUIDANCE:
  they are asked for because they are what gives the entry value in six months.

  THE STATUS GOES IN ITS FIELD, NOT APPENDED TO THE TITLE. This file is born
  without a real example on purpose — a fake one invites leaving it there — so
  the format is stated here or it gets guessed, and a guessed status ends up as
  a title suffix.

  WHEN TO WRITE ONE: when the answer to "why is it like this?" is not visible
  in the code. If it is visible, no entry is needed.

  REASON ≠ JUSTIFICATION: "the client asked for it" or "it is cleaner" are not
  reasons. A reason cites something that happened, something measured, or a
  real constraint. If the only reason is a preference, say it is a preference.

  FIGURES COME FROM A COMMAND, not from memory. A number written by eye looks
  verified precisely because it is a number, and ages without anyone looking.

  NUMBERING: sequential and never reused. If a number is skipped, leave it
  skipped and say so — recycling it breaks the links of whoever cited it.

  SIZE: no cap. This file is read **deliberately**, not every session, so
  growing costs no context. What matters is that each entry stands alone:
  whoever reads it in a year will not have the thread in front of them.

-->
