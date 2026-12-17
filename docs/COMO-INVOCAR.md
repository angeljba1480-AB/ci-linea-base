# Cómo invocar la línea base desde tu repositorio

## 1. Averigua el SHA

```bash
gh api repos/angeljba1480-AB/ci-linea-base/commits/main --jq .sha
```

## 2. Crea `.github/workflows/linea-base.yml` en tu repositorio

```yaml
name: linea-base
on:
  push:
    branches: [main]        # ← con filtro. Un `push:` desnudo junto a `pull_request:`
  pull_request:             #   revisa cada commit DOS veces y paga las dos.
  schedule:
    # El cron vive AQUÍ: un reusable con sólo `workflow_call` no se puede programar.
    # Elige tu propio minuto y no copies el del vecino: si todos los repositorios
    # comparten horario, se delata la ventana en que el guardián no está mirando, y
    # además se amontonan todos los jobs en el mismo minuto.
    - cron: '<MM> <HH> * * 1'
  workflow_dispatch: {}

# El concurrency va AQUÍ, en el job de quien llama, no dentro del reusable.
concurrency:
  group: linea-base-${{ github.workflow }}-${{ github.head_ref || github.ref_name }}
  cancel-in-progress: true

jobs:
  linea-base:
    uses: angeljba1480-AB/ci-linea-base/.github/workflows/verificar-linea-base.yml@PON_AQUI_EL_SHA_DE_40
    with:
      linea_base_ref: PON_AQUI_EL_MISMO_SHA_DE_40
```

### Por qué esa clave de `concurrency` y no otra

En un evento `push`, `github.head_ref` está **vacío** y el grupo cae en `github.ref_name` (el
nombre pelado de la rama). En un `pull_request`, `head_ref` vale ese mismo nombre pelado. Por
eso **`head_ref || ref_name` sí colapsa el par push/PR**, y `head_ref || ref` **no**: en `push`,
`github.ref` es `refs/heads/<rama>` y en `pull_request` es `refs/pull/<n>/merge` — dos grupos
distintos, cero cancelaciones.

### Trampa del `pull_request`

Para un PR ya abierto, el `concurrency` que cuenta es el de la **rama base**. Añadirlo en una
rama hoja no arregla los PR que ya están abiertos contra otra base.

## 3. Qué recibes

| salida | valor |
|---|---|
| `veredicto` | `intacta` o `violada` |
| resumen del job | la lista de casillas P incumplidas, si las hay |
| salida del job | `0` intacta · `1` violada · otro: el verificador no pudo correr |

Para encadenar:

```yaml
  avisar:
    needs: linea-base
    if: needs.linea-base.outputs.veredicto == 'violada'
    runs-on: ubuntu-latest
    permissions: { issues: write }
    steps:
      - run: gh issue create --title 'ALERTA: línea base violada' --body '...'
        env: { GH_TOKEN: '${{ github.token }}' }
```

## 4. Lo que tu repositorio tiene que seguir teniendo

El verificador **juzga tu repositorio, no éste**. Los artefactos que mide siguen viviendo en el
tuyo y este repositorio **no los puede prestar**: `LICENSE`, `NOTICE`, el bloque CANDADOS de
`.gitignore`, `.githooks/pre-push`, `.githooks/patrones-candados.txt`, `.sops.yaml`,
`secretos/`, `.github/workflows/secretos-historial.yml` y `docs/normas/CONTROLES.md`.

Para ponerlos la primera vez se usa `instalar-candados-git.sh` de la plantilla, **a mano y con
`--sin-commit`**. No está aquí a propósito: es un mutador, no un verificador.

## 5. Si eres una organización

`ntechnologymx`, `Silent4Devs` y `Silent4Labs` son organizaciones, así que su política de
Actions la controla un administrador de la organización, no el dueño de este repositorio. Si
*Settings → Actions → General* está en «Allow select actions and reusable workflows», hay que
añadir a la lista blanca:

```
angeljba1480-AB/*
```

Comodín y no una línea fijada a etiqueta: una entrada de lista blanca fijada a etiqueta o rama
**no coincide** cuando el repositorio consumidor usa *lockfiles*, porque la política comprueba
el SHA bloqueado y no la etiqueta. El tope de la lista son 1 000 entradas.
