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
TITULO="Amplitud by PRESIONLAB"
FORMATO='^(github_pat_|ghp_)[A-Za-z0-9_]{20,255}$'
ROJO=$'\e[31m'; VERDE=$'\e[32m'; GRIS=$'\e[90m'; NEG=$'\e[1m'; FIN=$'\e[0m'

error() { printf '\n  %s✗ %s%s\n\n' "$ROJO" "$1" "$FIN" >&2; exit 1; }
hay_whiptail() { command -v whiptail >/dev/null; }
aviso() { # aviso "Texto"
  if hay_whiptail; then whiptail --title "$TITULO" --msgbox "$1" 12 68 </dev/tty
  else printf '\n  %b\n\n' "$1" >&2; fi
}
pedir_codigo() {
  local r
  if hay_whiptail; then
    r=$(whiptail --title "$TITULO" --passwordbox \
      "Escribe o pega tu código de acceso.\n\nEs el que te dio PRESIONLAB (empieza por github_pat_). No se ve mientras lo escribes." \
      13 68 3>&1 1>&2 2>&3 </dev/tty) || exit 0
  else read -r -s -p "  Código de acceso: " r </dev/tty; echo >&2; fi
  printf '%s' "$r" | tr -d '[:space:]'
}
# comprobar código → ok | invalido | sin-acceso | sin-red
comprobar() {
  local c; c=$(curl -s -o /dev/null -w '%{http_code}' --max-time 20 -H "Authorization: Bearer $1" "https://api.github.com/repos/$REPO" || true)
  case "$c" in 200) echo ok ;; 401) echo invalido ;; 403|404) echo sin-acceso ;; *) echo sin-red ;; esac
}

clear 2>/dev/null || true
printf '\n  %sAmplitud%s.%s  %sby PRESIONLAB%s\n  %sPrimero Dios. Después, todo lo demás.%s\n\n' "$NEG" "$ROJO" "$FIN" "$GRIS" "$FIN" "$GRIS" "$FIN"
[[ $EUID -eq 0 ]] || error "Ejecútalo como root en la consola del nodo Proxmox."
command -v pct >/dev/null || error "Esto no parece un nodo Proxmox. Ábrelo en Datacenter → tu nodo → Shell."
command -v curl >/dev/null || error "Falta curl en este nodo (apt install curl)."

if hay_whiptail; then
  whiptail --title "$TITULO" --yes-button "Empezar" --no-button "Salir" --yesno \
    "Bienvenido.\n\nEste asistente crea un contenedor nuevo con Amplitud. No toca tus otros contenedores ni máquinas.\n\nSolo necesitas el código de acceso que te dio PRESIONLAB." 14 68 </dev/tty || exit 0
fi

codigo=""
for _ in 1 2 3; do
  c=$(pedir_codigo)
  if [[ -z "$c" ]]; then aviso "No escribiste ningún código."; continue; fi
  if [[ ! "$c" =~ $FORMATO ]]; then aviso "Ese no parece un código de acceso de Amplitud.\n\nCópialo completo, desde github_pat_ hasta el final."; continue; fi
  printf '  %s·%s Comprobando el código…\n' "$GRIS" "$FIN"
  case "$(comprobar "$c")" in
    ok) codigo="$c"; break ;;
    invalido) aviso "Ese código no es válido o ya venció.\n\nRevisa que esté completo o pide uno nuevo a PRESIONLAB." ;;
    sin-acceso) aviso "Ese código no tiene acceso a Amplitud.\n\nPide uno nuevo a PRESIONLAB." ;;
    *) error "No pude hablar con GitHub. Revisa la conexión a internet del nodo y vuelve a intentarlo." ;;
  esac
done
[[ -n "$codigo" ]] || error "No se pudo comprobar el código de acceso. Pide ayuda a PRESIONLAB."
printf '  %s✓%s Código de acceso válido\n' "$VERDE" "$FIN"

tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
curl -fsSL --max-time 60 -H "Authorization: Bearer $codigo" -H "Accept: application/vnd.github.raw" \
  "https://api.github.com/repos/$REPO/contents/$RUTA?ref=main" -o "$tmp" || error "No pude bajar el instalador. Vuelve a intentarlo en un momento."
head -1 "$tmp" | grep -q '^#!/usr/bin/env bash' || error "El instalador que bajé no es válido. Vuelve a intentarlo en un momento."

AMPLITUD_TOKEN="$codigo" AMPLITUD_REPO="$REPO" bash "$tmp"
