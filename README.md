# ci-linea-base — la línea base de CI, invocable

Repositorio **central** de los *workflows reusables* de la línea base DevSecOps. Los demás
repositorios **lo invocan**; no lo copian. La norma completa y la plantilla de adopción viven
en `estandares-devsecops-ia` (privado); aquí sólo está lo que se ejecuta.

> **Es público a propósito, y no por apertura.** Un *reusable* privado de una cuenta de
> **usuario** sólo puede servir a repositorios de esa misma cuenta: nunca a una organización.
> Como la línea base tiene que llegar a `ntechnologymx`, `Silent4Devs` y `Silent4Labs`, que
> son organizaciones, la única vía es la visibilidad pública. El código es propietario
> (ver `LICENSE`): público no significa libre.

## Qué hay

| workflow | qué comprueba | secretos | red |
|---|---|---|---|
| `verificar-linea-base.yml` | que los candados de git, la licencia, SOPS, el barrido programado y las 10 casillas P siguen puestos en el repositorio que llama | **ninguno** | **no** |

## Cómo se invoca

Ver [`docs/COMO-INVOCAR.md`](docs/COMO-INVOCAR.md). En resumen:

```yaml
jobs:
  linea-base:
    uses: angeljba1480-AB/ci-linea-base/.github/workflows/verificar-linea-base.yml@<SHA-40>
    with:
      linea_base_ref: <el-mismo-SHA-40>
```

**El SHA va dos veces, y es deliberado.** GitHub **no** aplica a los *reusables* su compuerta
«Require actions to be pinned to a full-length commit SHA», y los *workflow dependency
lockfiles* documentan explícitamente que «no fijan las llamadas a workflows reusables». Como
las etiquetas son mutables, este workflow **rechaza en duro** cualquier `linea_base_ref` que no
sea un SHA de 40 caracteres. Es la única forma de que la fijación sea verificable.

## Lo que este repositorio NO hace

- **No ahorra minutos de Actions.** Un reusable con sólo `workflow_call` **no se puede
  programar**: los crones semanales siguen viviendo en cada repositorio consumidor, y los
  minutos los paga siempre quien llama. Lo que se gana aquí es **coherencia**, no coste. El
  ahorro de coste son los filtros de disparador, que son otra cosa.
- **No lleva `concurrency`.** Un `group` fijo dentro de un reusable serializaría entre
  repositorios consumidores distintos, y si el `group` incluye `github.workflow` ese valor es
  el **del que llama**, no el de aquí. Hasta comprobar empíricamente si un `concurrency` de
  nivel superior en el archivo llamado surte efecto, el bloque va **en el job de quien
  llama**. El ejemplo de `docs/COMO-INVOCAR.md` lo trae.
- **No usa `secrets: inherit`.** GitHub lo documenta para llamadores de la misma organización
  o empresa, y aquí se cruza de cuenta de usuario a organización. Cuando un workflow necesite
  un secreto, lo declarará con nombre, uno por uno — y **validará que no esté vacío**, porque
  `required: true` sólo comprueba que el llamador lo *pase*, no que tenga *valor*: un secreto
  inexistente se resuelve a cadena vacía **sin error**, y un guardián sin credencial se pone
  verde y deja de avisar.
- **No instala ni modifica nada.** `instalar-candados-git.sh` es un mutador (escribe seis
  archivos, cambia `.git/config`, crea rama y commit) y por eso **no está aquí**: no tiene
  sitio en un workflow de verificación.

## Lo que aún no está aquí, y por qué

| pendiente | motivo |
|---|---|
| `secretos-historial` y el barrido de secretos | Deja su informe **sin rastrear en el árbol del cliente** con el SHA de commit completo y el SHA256 completo del secreto. Hay que reconducirlo a `$RUNNER_TEMP` antes de centralizarlo. |
| `vigilancia-huellas` | Las huellas son **canarios**: publicarlas aquí sería regalar la lista de cadenas a borrar. Tienen que venir de un `HUELLAS_FILE` del repositorio privado que llama, nunca de este repositorio. |
| `auditoria-clones` | Hoy trae `ntechnologymx` cableado como valor por defecto. En un repositorio público eso es filtrar el nombre de un cliente: pasa a ser una entrada obligatoria, sin defecto. |
| `compuertas` | Es el único que de verdad se rellena por proyecto: 9 copias en la cuenta y las 9 distintas entre sí. Necesita ~11 entradas y merece su propio diseño. |

## Seguridad

- Sólo `workflow_call`: este repositorio **no ejecuta nada por su cuenta**. Sin `push`, sin
  `pull_request`, sin `schedule`, no hay disparador que un fork pueda provocar.
- `permissions: contents: read` y `persist-credentials: false` en los dos checkouts.
- `CODEOWNERS` sobre `/.github/workflows/` y `/scripts/`: quien pueda empujar aquí cambia lo
  que corre dentro del runner de cada consumidor, con el token de ese consumidor.
- **Advertencia honesta para quien lo adopte:** las dependencias de un reusable las cubre el
  *lockfile* del repositorio **donde está definido**, no el del que lo llama. Es decir, el
  `actions/checkout` que corre dentro de tu runner lo decide **este** repositorio. Eso es un
  traslado de confianza, no una mitigación. Fíjalo por SHA y revisa los cambios.
