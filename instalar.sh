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
RUTA="despliegue/instalar.sh"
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
# Un error ya mostrado sale con este código: así quien llamó (un $(…) o el nodo, con pct exec) no lo repite.
UI_YA_MOSTRADO=97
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
    if [[ -n ${2:-} ]]; then printf '  %s%s%s\n' "$GR" "$2" "$FIN"; fi
    printf '\n'
  } >&2
  if ((BASH_SUBSHELL == 0)) && declare -F ui_al_fallar >/dev/null; then ui_al_fallar "$1" || true; fi
  exit "$UI_YA_MOSTRADO"
}
# Para la trampa ERR: si lo que falló ya mostró su error, no se repite (solo se marca el paso); si no, se avisa.
ui_fallo_linea() { # código línea
  trap - ERR
  if (($1 == UI_YA_MOSTRADO)); then
    ui_parar
    if ((UI_PASO)) && [[ -z ${PRESIONLAB_ANIDADO:-} ]]; then { printf '\n'; ui_cadena falla; printf '\n'; } >&2; fi
    if ((BASH_SUBSHELL == 0)) && declare -F ui_al_fallar >/dev/null; then ui_al_fallar "" || true; fi
    exit "$UI_YA_MOSTRADO"
  fi
  error "${UI_FALLO_TEXTO:-Algo falló a mitad de camino.}" "Falló en la línea $2"
}
# Ctrl+C: se para el indicador, se deja la terminal bien y se sale sin cajas de error.
ui_cancelar() {
  trap - ERR INT
  ui_parar; stty sane 2>/dev/null </dev/tty || true
  if [[ -n ${PRESIONLAB_ANIDADO:-} ]]; then exit 130; fi
  printf '\n\n  %s!%s %sCancelaste el instalador.%s\n' "$AM$NEG" "$FIN" "$AM" "$FIN" >&2
  if ((BASH_SUBSHELL == 0)) && declare -F ui_al_cancelar >/dev/null; then ui_al_cancelar || true; fi
  printf '\n' >&2
  exit 130
}
# Lee una tecla y dice cuál fue: enter, arriba, abajo, izquierda, derecha, borrar, esc, otra, fin, o «c:X» para
# un carácter. Las flechas llegan como varias letras (ESC [ B) y en la consola web de Proxmox pueden llegar con
# retraso: se espera un poco y se lee la secuencia entera, así nunca se cuela como texto ni se confunde con Esc.
ui_tecla() {
  local k="" s="" c="" seq=""
  if ! IFS= read -rsn1 k </dev/tty; then echo fin; return 0; fi
  case $k in
    ''|$'\n'|$'\r') echo enter ;;
    $'\x7f'|$'\b') echo borrar ;;
    $'\t') echo otra ;;
    $'\e')
      if ! IFS= read -rsn1 -t 0.4 s </dev/tty; then echo esc; return 0; fi
      if [[ $s != '[' && $s != O ]]; then echo otra; return 0; fi   # Alt+tecla
      while IFS= read -rsn1 -t 0.4 c </dev/tty; do
        seq+=$c
        if [[ $c == [A-Za-z~] ]] || ((${#seq} > 10)); then break; fi
      done
      case $seq in
        *A) echo arriba ;; *B) echo abajo ;; *C) echo derecha ;; *D) echo izquierda ;; *) echo otra ;;
      esac ;;
    [[:cntrl:]]) echo otra ;;
    *) printf 'c:%s\n' "$k" ;;
  esac
  return 0
}
# Corre un comando con un indicador que gira; sin terminal solo anota la línea. Devuelve lo que devuelve el comando.
girar() { # girar "Texto" comando…
  local m=$1 r=0; shift
  if [[ -z $UI_TECLAS || -n $UI_GIRO ]]; then info "$m…" >&2; "$@" || r=$?; return $r; fi   # a stderr: lo que devuelve el comando queda limpio
  ( trap - ERR INT; set +e; i=0; fr=(◐ ◓ ◑ ◒)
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
# Sí o No. S o N eligen, ←→ (o ↑↓) cambian la marcada, Enter acepta la marcada. Las demás teclas no hacen nada.
confirmar() { # confirmar "Texto" [si|no por defecto]
  local def=${2:-si} r t si=1
  if [[ -n ${UI_AUTO:-} ]] || ! ui_tty; then [[ $def == si ]]; return; fi
  [[ $def == si ]] || si=0
  printf '\n' >&2; ui_texto "$1"
  if [[ -z $UI_TECLAS ]]; then
    while :; do
      read -r -p "  $([[ $def == si ]] && echo "[S/n]" || echo "[s/N]") " r </dev/tty || return 1
      r=${r//[[:space:]]/}
      case ${r,,} in '') [[ $def == si ]]; return ;; s|si|sí|y|yes) return 0 ;; n|no) return 1 ;; esac
      printf '  Escribe s o n.\n' >&2
    done
  fi
  while :; do
    if ((si)); then printf '\r\e[2K  %s❯%s %s Sí %s   %sNo%s' "$AZ$NEG" "$FIN" "$AZ$NEG$SUB" "$FIN" "$GR" "$FIN" >&2
    else printf '\r\e[2K  %s❯%s %sSí%s   %s No %s' "$AZ$NEG" "$FIN" "$GR" "$FIN" "$AZ$NEG$SUB" "$FIN" >&2; fi
    t=$(ui_tecla)
    case $t in
      enter) break ;;
      c:s|c:S|c:y|c:Y) si=1; break ;;
      c:n|c:N) si=0; break ;;
      izquierda|derecha|arriba|abajo|c:h|c:l|c:j|c:k) si=$((1 - si)) ;;
      fin) printf '\n' >&2; return 1 ;;
    esac
  done
  if ((si)); then printf '\r\e[2K  %s✓%s Sí\n' "$VE" "$FIN" >&2; return 0; fi
  printf '\r\e[2K  %s✓%s No\n' "$VE" "$FIN" >&2; return 1
}
preguntar() { # preguntar "Texto" "por defecto" → imprime la respuesta
  local r
  if [[ -n ${UI_AUTO:-} ]] || ! ui_tty; then printf '%s' "$2"; return; fi
  printf '\n' >&2; ui_texto "$1"
  if [[ -n $UI_TECLAS ]]; then read -r -e -i "$2" -p $'  \001'"$AZ"$'\002❯\001'"$FIN"$'\002 ' r </dev/tty || r=""
  else read -r -p "  [$2] ❯ " r </dev/tty || r=""; fi
  r=${r#"${r%%[![:space:]]*}"}; r=${r%"${r##*[![:space:]]}"}   # sin espacios a los lados
  printf '%s' "${r:-$2}"
}
secreto() { # secreto "Etiqueta" ["Ayuda"] → imprime lo escrito; en pantalla se ve como puntos
  local r="" t
  printf '\n  %s%s%s\n' "$NEG" "$1" "$FIN" >&2
  if [[ -n ${2:-} ]]; then printf '  %s%s%s\n' "$GR" "$2" "$FIN" >&2; fi
  if [[ -z $UI_TECLAS ]]; then read -r -s -p "  ❯ " r </dev/tty || true; printf '\n' >&2; printf '%s' "$r"; return 0; fi
  printf '  %s❯%s ' "$AZ$NEG" "$FIN" >&2
  while :; do
    t=$(ui_tecla)
    case $t in
      enter|fin) break ;;
      borrar) if [[ -n $r ]]; then
                if ((${#r} <= 40)); then printf '\b \b' >&2; fi
                r=${r%?}
              fi ;;
      c:*) r+=${t#c:}; if ((${#r} <= 40)); then printf '%s●%s' "$GR" "$FIN" >&2; fi ;;
    esac   # flechas, Esc y demás teclas: no hacen nada
  done
  printf '\n' >&2; printf '%s' "$r"
}
# Menú: con flechas y la opción marcada (o con el número). «Nombre (detalle)» muestra el detalle en gris.
# Las flechas se quedan en la primera o la última opción (no se salen). Imprime la opción elegida;
# con Esc o q pregunta si quieres salir y, si dices que sí, no imprime nada.
elegir() { # elegir "Texto" opción descripción …
  local texto=$1 ops=() nom=() des=() i m=0 sel=0 t r n listo=""
  shift
  while (($# > 1)); do
    ops+=("$1")
    if [[ $2 =~ ^(.*[^ ])\ \((.+)\)$ ]]; then nom+=("${BASH_REMATCH[1]}"); des+=("${BASH_REMATCH[2]}"); else nom+=("$2"); des+=(""); fi
    shift 2
  done
  n=${#ops[@]}
  for i in "${!nom[@]}"; do if (($(ui_len "${nom[i]}") > m)); then m=$(ui_len "${nom[i]}"); fi; done
  printf '\n' >&2; ui_texto "$texto"; printf '\n' >&2
  if [[ -z $UI_TECLAS ]]; then
    for i in "${!ops[@]}"; do printf '    %d  %s\n' $((i + 1)) "$(ui_par "${nom[i]}" "${des[i]}" $((m + 3)))" >&2; done
    while :; do
      read -r -p "  Elige [1]: " r </dev/tty || return 0
      r=${r//[[:space:]]/}; r=${r:-1}
      if [[ $r =~ ^[0-9]{1,2}$ ]] && ((10#$r >= 1 && 10#$r <= n)); then printf '%s' "${ops[10#$r - 1]}"; return 0; fi
      printf '  Escribe un número del 1 al %d.\n' "$n" >&2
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
    t=$(ui_tecla)
    case $t in
      enter) listo=1 ;;
      arriba|izquierda|c:k) if ((sel > 0)); then sel=$((sel - 1)); fi ;;
      abajo|derecha|c:j) if ((sel < n - 1)); then sel=$((sel + 1)); fi ;;
      c:[1-9]) if ((${t#c:} <= n)); then sel=$((${t#c:} - 1)); listo=1; fi ;;
      esc|c:q|c:Q)
        printf '\n' >&2
        if confirmar "¿Salir del instalador? No se crea nada." no; then return 0; fi
        printf '\n' >&2; ui_texto "$texto"; printf '\n' >&2; continue ;;
      fin) printf '\n' >&2; return 0 ;;
    esac   # cualquier otra tecla no hace nada
    printf '\r\e[%dA' $((n + 1)) >&2
  done
}
# ---------- fin de Pantalla ----------
UI_APP="Amplitud$RO.$FIN"   # el punto rojo de Amplitud
trap ui_cancelar INT

# ---------- El ticket (diseño D, aprobado el 23 dic 2026; el mismo bloque en el lanzador y en el instalador) ----------
# En el nodo, la instalación se ve como el recibo de una caja: una tira de 46 columnas en el centro, con puntos guía
# hasta cada valor, que se va llenando mientras instala y termina con el QR y el código de instalación.
TK_W=46; TK_ABIERTO=""; TK_FILA=""; MESES_C=(ene feb mar abr may jun jul ago sep oct nov dic)
# El rojo de Amplitud es el acento (antes azul); el botón marcado va con fondo rojo; el QR, negro sobre blanco.
MARCA=$RO; TK_SEL="$NEG[ "; TK_SEL_FIN=" ]$FIN"; TK_QR=""
case "$UI_PROF" in
  24) MARCA=$'\e[38;2;255;77;94m'; TK_SEL=$'\e[1;97;48;2;224;0;26m'; TK_SEL_FIN=$FIN; TK_QR=$'\e[38;2;0;0;0;48;2;255;255;255m' ;;
  256) MARCA=$'\e[38;5;203m'; TK_SEL=$'\e[1;97;48;5;160m'; TK_SEL_FIN=$FIN; TK_QR=$'\e[38;5;16;48;5;231m' ;;
  16) TK_SEL=$'\e[1;97;41m'; TK_SEL_FIN=$FIN; TK_QR=$'\e[30;107m' ;;
esac
AZ=$MARCA; AZUL=$MARCA
tk_x() { local x=$(((UI_W + 2 - TK_W) / 2)); ((x < 2)) && x=2; printf '%*s' "$x" ''; }
tk_linea() { # tk_linea "contenido" → una línea del ticket (mide sin colores)
  local n=$((TK_W - 4 - $(ui_len "$1"))); ((n < 0)) && n=0
  printf '%s%s│%s %s%*s %s│%s\n' "$(tk_x)" "$LI" "$FIN" "$1" "$n" '' "$LI" "$FIN"
}
tk_centro() { local n=$(((TK_W - 4 - $(ui_len "$1")) / 2)); ((n < 0)) && n=0; tk_linea "$(printf '%*s' "$n" '')$1"; }
tk_tope()    { printf '%s%s┌%s┐%s\n' "$(tk_x)" "$LI" "$(ui_rep ─ $((TK_W - 2)))" "$FIN"; }
tk_pie()     { printf '%s%s└%s┘%s\n' "$(tk_x)" "$LI" "$(ui_rep ─ $((TK_W - 2)))" "$FIN"; }
tk_corte()   { printf '%s%s├%s┤%s\n' "$(tk_x)" "$LI" "$(ui_rep ' ─' $(((TK_W - 2) / 2)))" "$FIN"; }
tk_dientes() { printf '%s%s%s%s\n' "$(tk_x)" "$LI" "$(ui_rep '╲╱' $((TK_W / 2)))" "$FIN"; }
tk_fila_txt() { # tk_fila_txt "Etiqueta" "valor" [color del valor] [marca] → «Etiqueta ......... valor ✓»
  local et=$1 v=$2 c=${3:-} m=${4:-} n
  n=$((TK_W - 4 - ${#et} - ${#v} - 2 - (${#m} ? 2 : 0)))
  if ((n < 1)); then v="${v:0:$((${#v} + n - 2))}…"; n=1; fi
  printf '%s %s%s%s %s%s%s%s' "$et" "$LI" "$(ui_rep . "$n")" "$FIN" "$c" "$v" "$FIN" "${m:+ $m}"
}
tk_puntos() { tk_linea "$(tk_fila_txt "$@")"; }
tk_cabeza() { # tk_cabeza "Instalación" → el encabezado del ticket, con la fecha y la hora
  local m; m=$(date +%-m)
  tk_tope; tk_linea ""
  tk_centro "${NEG}Amplitud$FIN$NEG$MARCA.$FIN"
  tk_centro "${GR}by PRESION$FIN${MARCA}LAB$FIN"   # como en la app: by pequeño, PRESION gris y LAB rojo
  tk_centro "$GR$UI_QUE$FIN"; tk_linea ""
  tk_centro "$GR${1:-Instalación} · $(date +%-d) ${MESES_C[m - 1]} $(date +%Y) · $(date +%H:%M)$FIN"
  tk_corte
}
# comprobar código → ok | invalido | sin-acceso | sin-red
comprobar() {
  local c; c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 --retry 2 -H "Authorization: Bearer $1" "https://api.github.com/repos/$REPO" || true)
  case "$c" in 200) echo ok ;; 401) echo invalido ;; 403|404) echo sin-acceso ;; *) echo sin-red ;; esac
}

if [[ -n $UI_TECLAS ]]; then clear 2>/dev/null || true; fi
[[ $EUID -eq 0 ]] || error "Ejecútalo como root en la consola del nodo Proxmox."
command -v pct >/dev/null || error "Esto no parece un nodo Proxmox. Ábrelo en Datacenter → tu nodo → Shell."
command -v curl >/dev/null || error "Falta curl en este nodo (apt install curl)."

printf '\n'; tk_cabeza "Bienvenida"
tk_linea "Este asistente crea un contenedor nuevo"
tk_linea "con Amplitud. No toca tus otros"
tk_linea "contenedores ni máquinas."; tk_linea ""
tk_linea "${GR}Solo necesitas el código de acceso que$FIN"; tk_linea "${GR}te dio PRESIONLAB.$FIN"; tk_linea ""
tk_pie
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
girar "Bajando el instalador" curl -fsSL --max-time 60 --retry 3 -H "Authorization: Bearer $codigo" -H "Accept: application/vnd.github.raw" \
  "https://api.github.com/repos/$REPO/contents/$RUTA?ref=main" -o "$tmp" || error "No pude bajar el instalador. Vuelve a intentarlo en un momento."
grep -q '^#!/usr/bin/env bash' < <(head -1 "$tmp") || error "El instalador que bajé no es válido. Vuelve a intentarlo en un momento."

AMPLITUD_TOKEN="$codigo" AMPLITUD_REPO="$REPO" PRESIONLAB_COLOR="$UI_PROF" bash "$tmp"
