#!/usr/bin/env bash
# =============================================================================
#  Amplitud by PRESIONLAB · instalador para Proxmox VE
#
#  En la consola del nodo Proxmox (como root), una sola línea:
#    bash -c "$(curl -fsSL https://raw.githubusercontent.com/indigo2121/amplitud-instalar/main/instalar.sh)"
#
#  Este archivo es público y no contiene nada secreto: pide el código de acceso que PRESIONLAB entrega a cada
#  casa, lo comprueba y con él baja y abre el instalador de Amplitud, que sigue guiando paso a paso.
#  Uso solo con autorización de PRESIONLAB. © 2026 PRESIONLAB. Todos los derechos reservados.
# =============================================================================
set -Eeuo pipefail

REPO="${AMPLITUD_REPO:-indigo2121/amplitud}"
RUTA="03-sistema/despliegue/instalar.sh"
FORMATO='^(github_pat_|ghp_)[A-Za-z0-9_]{20,255}$'
UI_APP=Amplitud; UI_QUE="Primero Dios. Después, todo lo demás."; UI_DONDE=Proxmox; UI_PASOS=(); UI_AUTO=""
# ---------- Pantalla · línea PresionLAB (el mismo bloque en todos los instaladores; ver instalador/README) ----------
# Antes de este bloque: UI_APP, UI_QUE (qué es), UI_DONDE (Linux, Proxmox…), UI_PASOS (pasos con barra de progreso)
# y UI_AUTO (sin preguntas). Sin terminal, con NO_COLOR o TERM=dumb sale en texto simple, sin colores ni flechas.
ui_tty() { { : </dev/tty; } 2>/dev/null; }
ui_colores() {
  local claro=0 prof=${PRESIONLAB_COLOR:-}
  [[ -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb ]] || prof=""
  if [[ -z ${PRESIONLAB_COLOR+x} && -z ${NO_COLOR:-} && ${TERM:-dumb} != dumb && -t 2 ]]; then
    case "${COLORTERM:-}:${TERM:-}" in *truecolor*|*24bit*) prof=24 ;; *256color*) prof=256 ;; *) prof=16 ;; esac
  fi
  [[ ${COLORFGBG:-} =~ \;(7|15)$ ]] && claro=1
  UI_PROF=$prof; NEG=""; FIN=""; SUB=""; AZ=""; VE=""; RO=""; AM=""; GR=""; LI=""
  [[ -n $prof ]] || return 0
  NEG=$'\e[1m'; FIN=$'\e[0m'; SUB=$'\e[4m'; GR=$'\e[90m'
  case "$prof:$claro" in
    24:0) AZ=$'\e[38;2;77;141;247m'; VE=$'\e[38;2;91;201;138m'; RO=$'\e[38;2;242;124;116m'; AM=$'\e[38;2;232;176;74m'; LI=$'\e[38;2;58;61;68m' ;;
    24:1) AZ=$'\e[38;2;26;102;224m'; VE=$'\e[38;2;30;122;69m'; RO=$'\e[38;2;180;35;24m'; AM=$'\e[38;2;138;83;0m'; LI=$'\e[38;2;200;204;210m' ;;
    256:0) AZ=$'\e[38;5;69m'; VE=$'\e[38;5;78m'; RO=$'\e[38;5;210m'; AM=$'\e[38;5;179m'; LI=$'\e[38;5;238m' ;;
    256:1) AZ=$'\e[38;5;26m'; VE=$'\e[38;5;28m'; RO=$'\e[38;5;124m'; AM=$'\e[38;5;94m'; LI=$'\e[38;5;252m' ;;
    *) AZ=$'\e[94m'; VE=$'\e[32m'; RO=$'\e[31m'; AM=$'\e[33m'; LI=$'\e[90m' ;;
  esac
}
ui_colores
ROJO=$RO; VERDE=$VE; AZUL=$AZ; GRIS=$GR
UI_TECLAS=""; [[ -n $NEG ]] && ui_tty && UI_TECLAS=1
UI_W=${COLUMNS:-}; [[ $UI_W =~ ^[0-9]+$ ]] || UI_W=$(tput cols 2>/dev/null || true); [[ $UI_W =~ ^[0-9]+$ ]] || UI_W=80
((UI_W > 80)) && UI_W=80; ((UI_W < 50)) && UI_W=50; UI_W=$((UI_W - 2))
UI_PASO=0; UI_T0=""; UI_GIRO=""; UI_FALLO="${UI_FALLO:-No se pudo seguir}"

ui_len() { local n; n=$(printf '%s' "$1" | sed $'s/\e\\[[0-9;]*m//g' | LC_ALL=C tr -d '\200-\277' | wc -c); echo $((n)); }
ui_rep() { local s=""; (($2 > 0)) && printf -v s '%*s' "$2" ''; printf '%s' "${s// /$1}"; }
ui_par() { local n=$(( ${3:-23} - $(ui_len "$1") )); ((n < 1)) && n=1; printf '%s%*s%s' "$1" "$n" '' "$2"; }   # etiqueta valor [ancho]
ui_tiempo() { local s=$((SECONDS - ${UI_T0:-$SECONDS})); ((s < 60)) && echo "$s s" || echo "$((s / 60)) min $((s % 60)) s"; }

logo() {
  [[ -z ${PRESIONLAB_ANIDADO:-}${PRESIONLAB_SIN_LOGO:-} ]] || return 0
  local der="$UI_DONDE${UI_VERSION:+ · $UI_VERSION}"
  printf '\n  %s▌%s %s%s%s%*s%s%s%s\n' "$AZ" "$FIN" "$NEG" "$UI_APP" "$FIN" $((UI_W - 4 - $(ui_len "$UI_APP") - $(ui_len "$der"))) '' "$GR" "$der" "$FIN"
  printf '  %s▌%s %sby%s %sPresion%s%s%sLAB%s %s· %s%s\n' "$AZ" "$FIN" "$GR" "$FIN" "$NEG" "$FIN" "$NEG" "$AZ" "$FIN" "$GR" "$UI_QUE" "$FIN"
  printf '  %s%s%s\n' "$LI" "$(ui_rep ─ $((UI_W - 2)))" "$FIN"
}
# Los pasos en una línea: ✓ hechos, ◐ el de ahora (✗ si falló), ○ los que faltan.
ui_cadena() { # [falla]
  local i n=${#UI_PASOS[@]} s="" der
  for i in "${!UI_PASOS[@]}"; do
    if ((i + 1 < UI_PASO)); then s+="$VE✓$FIN ${UI_PASOS[i]}   "
    elif ((i + 1 == UI_PASO)) && [[ ${1:-} == falla ]]; then s+="$RO$NEG✗ ${UI_PASOS[i]}$FIN   "
    elif ((i + 1 == UI_PASO && UI_PASO < n)); then s+="$AZ$NEG◐$FIN $NEG${UI_PASOS[i]}$FIN   "
    elif ((i + 1 == UI_PASO)); then s+="$VE✓$FIN ${UI_PASOS[i]}   "
    else s+="$LI○$FIN $GR${UI_PASOS[i]}$FIN   "; fi
  done
  if ((UI_PASO == n)) && [[ ${1:-} != falla ]]; then der=$(ui_tiempo); else der="$UI_PASO de $n"; fi
  printf '  %s%*s%s%s%s\n' "$s" $((UI_W - 2 - $(ui_len "$s") - $(ui_len "$der"))) '' "$GR" "$der" "$FIN"
}
titulo() {
  local i k=0 n=${#UI_PASOS[@]} w=$((UI_W - 2)) lleno
  for i in "${!UI_PASOS[@]}"; do [[ ${UI_PASOS[i]} == "$1" ]] && k=$((i + 1)); done
  if ((k == 0)); then printf '\n  %s▌%s %s%s%s\n' "$AZ" "$FIN" "$NEG" "$1" "$FIN"; return 0; fi
  if [[ -n ${PRESIONLAB_ANIDADO:-} ]]; then printf '  %s▸%s %s\n' "$AZ" "$FIN" "$1"; return 0; fi
  [[ -n $UI_T0 ]] || UI_T0=$SECONDS
  UI_PASO=$k; lleno=$((w * k / n))
  printf '\n'; ui_cadena
  printf '  %s%s%s%s%s\n' "$AZ" "$(ui_rep ━ "$lleno")" "$LI" "$(ui_rep ─ $((w - lleno)))" "$FIN"
}
info()  { printf '  %s·%s %s\n' "$GR" "$FIN" "$1"; }
bien()  { printf '  %s✓%s %s\n' "$VE" "$FIN" "$1"; }
aviso() { printf '  %s!%s %s%s%s\n' "$AM$NEG" "$FIN" "$AM" "$1" "$FIN"; }
# Caja con borde de color: ui_caja color "título" línea… ("" deja una línea vacía).
ui_caja() {
  local c=$1 t=$2 w=$((UI_W - 2)) l n; shift 2
  if [[ -n $t ]]; then printf '  %s╭─ %s%s%s%s %s╮%s\n' "$c" "$NEG" "$t" "$FIN" "$c" "$(ui_rep ─ $((w - 5 - $(ui_len "$t"))))" "$FIN"
  else printf '  %s╭%s╮%s\n' "$c" "$(ui_rep ─ $((w - 2)))" "$FIN"; fi
  for l in "$@"; do n=$((w - 5 - $(ui_len "$l"))); ((n < 0)) && n=0; printf '  %s│%s   %s%*s%s│%s\n' "$c" "$FIN" "$l" "$n" '' "$c" "$FIN"; done
  printf '  %s╰%s╯%s\n' "$c" "$(ui_rep ─ $((w - 2)))" "$FIN"
}
ui_parar() { [[ -n $UI_GIRO ]] || return 0; kill "$UI_GIRO" 2>/dev/null || true; wait "$UI_GIRO" 2>/dev/null || true; UI_GIRO=""; printf '\r\e[2K' >&2; }
error() { # error "qué pasó" [dónde falló]
  ui_parar
  local l lineas=("" ) primera=1
  while IFS= read -r l; do
    if ((primera)); then lineas+=("$RO$NEG✗$FIN  $NEG$l$FIN"); primera=0; else lineas+=("   $l"); fi
  done < <(printf '%s\n' "$1" | fold -s -w $((UI_W - 14)))
  lineas+=("" "$(ui_par "${GR}Si sigue${FIN}" "escribe a PresionLAB con lo que salió arriba" 12)" "")
  {
    printf '\n'
    if ((UI_PASO)); then ui_cadena falla; printf '\n'; fi
    ui_caja "$RO" "$UI_FALLO" "${lineas[@]}"
    [[ -z ${2:-} ]] || printf '  %s%s%s\n' "$GR" "$2" "$FIN"
    printf '\n'
  } >&2
  if declare -F ui_al_fallar >/dev/null; then ui_al_fallar "$1" || true; fi
  exit 1
}
# Corre un comando con un indicador que gira; sin terminal solo anota la línea. Devuelve lo que devuelve el comando.
girar() { # girar "Texto" comando…
  local m=$1 r=0; shift
  if [[ -z $UI_TECLAS || -n $UI_GIRO ]]; then info "$m…" >&2; "$@" || r=$?; return $r; fi   # a stderr: lo que devuelve el comando queda limpio
  ( trap - ERR; set +e; i=0; fr=(◐ ◓ ◑ ◒)
    while kill -0 $$ 2>/dev/null; do printf '\r  %s%s%s %s%s…%s ' "$AZ" "${fr[i++ % 4]}" "$FIN" "$m" "$GR" "$FIN" >&2; sleep 0.12; done ) >/dev/null &
  UI_GIRO=$!
  "$@" || r=$?
  ui_parar
  return $r
}
ui_texto() { # primera línea en negrita, las demás en gris
  local l primera=1
  while IFS= read -r l; do
    if ((primera)); then printf '  %s%s%s\n' "$NEG" "$l" "$FIN" >&2; primera=0; else printf '  %s%s%s\n' "$GR" "$l" "$FIN" >&2; fi
  done < <(printf '%b\n' "$1")
}
confirmar() { # confirmar "Texto" [si|no por defecto]
  local def=${2:-si} r
  if [[ -n ${UI_AUTO:-} ]] || ! ui_tty; then [[ $def == si ]]; return; fi
  printf '\n' >&2; ui_texto "$1"
  read -r -p "  ${AZ}❯${FIN} $([[ $def == si ]] && echo "${NEG}S${FIN}${GR}/n${FIN}" || echo "${GR}s/${FIN}${NEG}N${FIN}") " r </dev/tty || return 1
  [[ "${r:-$([[ $def == si ]] && echo s)}" =~ ^[sS] ]]
}
preguntar() { # preguntar "Texto" "por defecto" → imprime la respuesta
  local r
  if [[ -n ${UI_AUTO:-} ]] || ! ui_tty; then printf '%s' "$2"; return; fi
  printf '\n' >&2; ui_texto "$1"
  if [[ -n $UI_TECLAS ]]; then read -r -e -i "$2" -p $'  \001'"$AZ"$'\002❯\001'"$FIN"$'\002 ' r </dev/tty || r=""
  else read -r -p "  [$2] ❯ " r </dev/tty || r=""; fi
  printf '%s' "${r:-$2}"
}
secreto() { # secreto "Etiqueta" ["Ayuda"] → imprime lo escrito; en pantalla se ve como puntos
  local r="" k
  printf '\n  %s%s%s\n' "$NEG" "$1" "$FIN" >&2
  [[ -z ${2:-} ]] || printf '  %s%s%s\n' "$GR" "$2" "$FIN" >&2
  if [[ -z $UI_TECLAS ]]; then read -r -s -p "  ❯ " r </dev/tty || true; printf '\n' >&2; printf '%s' "$r"; return 0; fi
  printf '  %s❯%s ' "$AZ$NEG" "$FIN" >&2
  while IFS= read -rsn1 k </dev/tty; do
    case $k in
      '') break ;;
      $'\x7f'|$'\b') [[ -n $r ]] || continue; ((${#r} <= 40)) && printf '\b \b' >&2; r=${r%?} ;;
      $'\e') IFS= read -rsn2 -t 0.05 k </dev/tty || true ;;
      *) r+=$k; ((${#r} <= 40)) && printf '%s●%s' "$GR" "$FIN" >&2 ;;
    esac
  done
  printf '\n' >&2; printf '%s' "$r"
}
# Menú: con flechas y la opción marcada (o con el número). «Nombre (detalle)» muestra el detalle en gris.
# Imprime la opción elegida; si se cancela (Esc, q), no imprime nada.
elegir() { # elegir "Texto" opción descripción …
  local texto=$1 ops=() nom=() des=() i m=0 sel=0 k r n listo=""
  shift
  while (($# > 1)); do
    ops+=("$1")
    if [[ $2 =~ ^(.*[^ ])\ \((.+)\)$ ]]; then nom+=("${BASH_REMATCH[1]}"); des+=("${BASH_REMATCH[2]}"); else nom+=("$2"); des+=(""); fi
    shift 2
  done
  n=${#ops[@]}
  for i in "${!nom[@]}"; do (($(ui_len "${nom[i]}") > m)) && m=$(ui_len "${nom[i]}"); done
  printf '\n' >&2; ui_texto "$texto"; printf '\n' >&2
  if [[ -z $UI_TECLAS ]]; then
    for i in "${!ops[@]}"; do printf '    %d  %s\n' $((i + 1)) "$(ui_par "${nom[i]}" "${des[i]}" $((m + 3)))" >&2; done
    while :; do
      read -r -p "  Elige [1]: " r </dev/tty || return 0
      r=${r:-1}; [[ $r =~ ^[0-9]{1,2}$ ]] && ((10#$r >= 1 && 10#$r <= n)) && { printf '%s' "${ops[10#$r - 1]}"; return 0; }
    done
  fi
  while :; do
    for i in "${!ops[@]}"; do
      if ((i == sel)); then printf '\r\e[2K  %s❯%s %s\n' "$AZ$NEG" "$FIN" "$(ui_par "$AZ$NEG${nom[i]}$FIN" "${des[i]}" $((m + 3)))" >&2
      else printf '\r\e[2K    %s\n' "$(ui_par "${nom[i]}" "$GR${des[i]}$FIN" $((m + 3)))" >&2; fi
    done
    printf '\r\e[2K\n\r\e[2K  %s↑↓%s %smoverte%s   %sEnter%s %selegir%s   %s1–%d%s %satajo%s   %sEsc%s %ssalir%s' \
      "$NEG" "$FIN" "$GR" "$FIN" "$NEG" "$FIN" "$GR" "$FIN" "$NEG" "$n" "$FIN" "$GR" "$FIN" "$NEG" "$FIN" "$GR" "$FIN" >&2
    if [[ -n $listo ]]; then printf '\n' >&2; printf '%s' "${ops[sel]}"; return 0; fi
    IFS= read -rsn1 k </dev/tty || { printf '\n' >&2; return 0; }
    case $k in
      '') listo=1 ;;
      $'\e') IFS= read -rsn2 -t 0.05 r </dev/tty || r=""
             case $r in '[A'|'OA') ((sel = (sel + n - 1) % n)) ;; '[B'|'OB') ((sel = (sel + 1) % n)) ;; '') printf '\n' >&2; return 0 ;; esac ;;
      k) ((sel = (sel + n - 1) % n)) ;;
      j) ((sel = (sel + 1) % n)) ;;
      q|Q) printf '\n' >&2; return 0 ;;
      [1-9]) if ((k <= n)); then sel=$((k - 1)); listo=1; fi ;;
    esac
    printf '\r\e[%dA' $((n + 1)) >&2
  done
}
# ---------- fin de Pantalla ----------
UI_APP="Amplitud$RO.$FIN"   # el punto rojo de Amplitud
# comprobar código → ok | invalido | sin-acceso | sin-red
comprobar() {
  local c; c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 -H "Authorization: Bearer $1" "https://api.github.com/repos/$REPO" || true)
  case "$c" in 200) echo ok ;; 401) echo invalido ;; 403|404) echo sin-acceso ;; *) echo sin-red ;; esac
}

clear 2>/dev/null || true
logo
[[ $EUID -eq 0 ]] || error "Ejecútalo como root en la consola del nodo Proxmox."
command -v pct >/dev/null || error "Esto no parece un nodo Proxmox. Ábrelo en Datacenter → tu nodo → Shell."
command -v curl >/dev/null || error "Falta curl en este nodo (apt install curl)."

printf '\n  Este asistente crea un contenedor nuevo con Amplitud.\n  %sNo toca tus otros contenedores ni máquinas. Solo necesitas el código de acceso.%s\n' "$GR" "$FIN"
confirmar "¿Empezamos?" || exit 0

codigo=""
for _ in 1 2 3; do
  c=$(secreto "Código de acceso" "Te lo dio PRESIONLAB (empieza por github_pat_). Por seguridad, lo que escribes se ve como puntos." | tr -d '[:space:]')
  if [[ -z "$c" ]]; then aviso "No escribiste ningún código."; continue; fi
  if [[ ! "$c" =~ $FORMATO ]]; then aviso "Ese no parece un código de acceso de Amplitud. Cópialo completo, desde github_pat_ hasta el final."; continue; fi
  case "$(girar "Comprobando el código" comprobar "$c")" in
    ok) codigo="$c"; break ;;
    invalido) aviso "Ese código no es válido o ya venció. Revisa que esté completo o pide uno nuevo a PRESIONLAB." ;;
    sin-acceso) aviso "Ese código no tiene acceso a Amplitud. Pide uno nuevo a PRESIONLAB." ;;
    *) error "No pude hablar con GitHub. Revisa la conexión a internet del nodo y vuelve a intentarlo." ;;
  esac
done
[[ -n "$codigo" ]] || error "No se pudo comprobar el código de acceso. Pide ayuda a PRESIONLAB."
bien "Código de acceso válido"

tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
girar "Bajando el instalador" curl -fsSL --max-time 60 -H "Authorization: Bearer $codigo" -H "Accept: application/vnd.github.raw" \
  "https://api.github.com/repos/$REPO/contents/$RUTA?ref=main" -o "$tmp" || error "No pude bajar el instalador. Vuelve a intentarlo en un momento."
head -1 "$tmp" | grep -q '^#!/usr/bin/env bash' || error "El instalador que bajé no es válido. Vuelve a intentarlo en un momento."

AMPLITUD_TOKEN="$codigo" AMPLITUD_REPO="$REPO" PRESIONLAB_COLOR="$UI_PROF" bash "$tmp"
