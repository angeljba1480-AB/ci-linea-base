#!/usr/bin/env bash
# Comprueba que los candados de la línea base siguen puestos en ESTE clon.
# Corre igual en tu equipo y en CI (lo llama .github/workflows/linea-base.yml).
# Salida: 0 = intacta · 1 = violada (el detalle va al informe) · 2 = no es un repo git.
# No imprime valores de credenciales: solo nombres de archivo y reglas.
set -u

INFORME=""
while [ $# -gt 0 ]; do
  case "$1" in
    --informe) INFORME=${2:-}; shift 2;;
    -h|--help) echo "uso: verificar-linea-base.sh [--informe archivo.md]"; exit 0;;
    *) echo "opción desconocida: $1" >&2; exit 2;;
  esac
done

git rev-parse --git-dir >/dev/null 2>&1 || { echo "ERROR: no es un repositorio git" >&2; exit 2; }
raiz=$(git rev-parse --show-toplevel); cd "$raiz" || exit 2

tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
det="$tmp/detalle"; : > "$det"
fallos=0
falla() { printf '%s\n' "- $1" >> "$det"; fallos=$((fallos+1)); }

# ---- P-01 licencia propietaria con titular real ----
if [ ! -f LICENSE ] || [ ! -f NOTICE ]; then
  falla "P-01: falta LICENSE o NOTICE"
elif grep -qE '\{\{[A-Z_]+\}\}' LICENSE NOTICE 2>/dev/null; then
  falla "P-01: LICENSE/NOTICE con marcadores sin rellenar (aplicar con --titular)"
fi

# ---- P-02 reglas del .gitignore ----
grep -q 'CANDADOS:BEGIN' .gitignore 2>/dev/null || falla "P-02: el bloque CANDADOS del .gitignore ya no está"
for regla in '.env' '*.pem' 'secretos/*'; do
  grep -qxF "$regla" .gitignore 2>/dev/null || falla "P-02: falta la regla $regla en .gitignore"
done

# ---- P-02 lo que de verdad importa: nada versionado que los CANDADOS prohíban ----
# Se juzga solo con las reglas del bloque CANDADOS, en un repo de usar y tirar, para no culpar a la
# línea base de reglas propias del repo anteriores a ella. Las negaciones ('!') permiten a propósito:
# por eso se lee la regla ganadora con -v, ya que check-ignore -q también devuelve 0 con una negación.
lista=".githooks/patrones-candados.txt"
bloque="$tmp/bloque"
if [ -f "$lista" ]; then
  grep -vE '^\s*(#|$)' "$lista" > "$bloque"
else
  falla "P-02: falta .githooks/patrones-candados.txt (lo repone el instalador); juzgo con el bloque CANDADOS"
  awk '/CANDADOS:BEGIN/{d=1; next} /CANDADOS:END/{d=0} d' .gitignore 2>/dev/null | grep -vE '^\s*(#|$)' > "$bloque"
fi
del_kit="$tmp/kit"; ajenos="$tmp/ajenos"; : > "$del_kit"; : > "$ajenos"
if [ -s "$bloque" ]; then
  m="$tmp/m"; mkdir -p "$m"; git -C "$m" init -q 2>/dev/null; cp "$bloque" "$m/.gitignore"
  git ls-files -z | while IFS= read -r -d '' f; do
    r=$(git -C "$m" check-ignore -v --no-index "$f" 2>/dev/null) || continue
    patron=${r#*:*:}; patron=${patron%%$'\t'*}
    case "$patron" in '!'*) continue;; esac
    printf '%s|%s\n' "$patron" "$f" >> "$del_kit"
  done
fi
# Aviso aparte: tapados por reglas propias del repo. No fallan la línea base.
git ls-files -z | while IFS= read -r -d '' f; do
  grep -q "|$f\$" "$del_kit" 2>/dev/null && continue
  r=$(git check-ignore -v --no-index "$f" 2>/dev/null) || continue
  patron=${r#*:*:}; patron=${patron%%$'\t'*}
  case "$patron" in '!'*) continue;; esac
  printf '%s|%s (%s)\n' "$patron" "$f" "${r%%:*}" >> "$ajenos"
done
if [ -s "$del_kit" ]; then
  falla "P-02: $(grep -c . "$del_kit") archivo(s) versionado(s) que los candados prohíben:"
  sed 's/|/  <-  /; s/^/    - /' "$del_kit" >> "$det"
fi
if [ -s "$ajenos" ]; then
  { echo; echo "Avisos (reglas propias del repo, anteriores a la línea base; no fallan):"
    sed 's/|/  <-  /; s/^/    - /' "$ajenos"; } > "$tmp/avisos"
fi

# ---- P-03 hook disponible para quien clone ----
if [ ! -f .githooks/pre-push ]; then
  falla "P-03: no hay .githooks/pre-push en el repo"
elif ! grep -q gitleaks .githooks/pre-push 2>/dev/null; then
  falla "P-03: el hook pre-push ya no escanea con gitleaks"
fi

# ---- P-05 barrido del historial programado ----
if [ ! -f .github/workflows/secretos-historial.yml ]; then
  falla "P-05: falta el workflow de barrido del historial"
elif ! grep -q 'schedule' .github/workflows/secretos-historial.yml; then
  falla "P-05: el barrido del historial ya no está programado"
fi

# ---- P-07 secretos solo cifrados ----
[ -f .sops.yaml ] || falla "P-07: falta .sops.yaml"
if [ -d secretos ]; then
  malos=$(find secretos -type f ! -name '*.enc.yaml' ! -name 'LEEME.md' ! -name '.gitkeep' 2>/dev/null | head -20)
  if [ -n "$malos" ]; then
    falla "P-07: archivos sin cifrar en secretos/:"
    printf '%s\n' "$malos" | sed 's/^/    - /' >> "$det"
  fi
fi

# ---- casillas de control completas ----
# En el repo que ALOJA la plantilla las casillas viven en plantilla/, no en docs/normas/.
ctrl="docs/normas/CONTROLES.md"
[ -f "$ctrl" ] || [ ! -f "plantilla/docs/normas/CONTROLES.md" ] || ctrl="plantilla/docs/normas/CONTROLES.md"
if [ -f "$ctrl" ]; then
  n=$(grep -cE '^\| *P-[0-9]+ ' "$ctrl" 2>/dev/null); n=${n:-0}
  [ "$n" -ge 10 ] || falla "casillas: solo $n de 10 filas P en $ctrl"
else
  falla "casillas: falta docs/normas/CONTROLES.md"
fi

# ---- informe ----
salida="$tmp/salida"
if [ "$fallos" -gt 0 ]; then
  { echo "## Candados ($fallos problema(s))"; echo; cat "$det"; cat "$tmp/avisos" 2>/dev/null; } > "$salida"
else
  : > "$salida"
fi
[ -n "$INFORME" ] && cp "$salida" "$INFORME"
if [ "$fallos" -gt 0 ]; then cat "$salida"; exit 1; fi
echo "Línea base intacta: candados, licencia, SOPS, barrido programado, guardián y 10 casillas P."
[ -f "$tmp/avisos" ] && cat "$tmp/avisos"
exit 0
