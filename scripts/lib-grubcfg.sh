# shellcheck shell=bash
# Read-only grub.cfg reader for scripts/preflight-boot.sh. It finds an entry the way GRUB names one (a title, an id,
# a number, or a "submenu>entry" path of those) and prints what the entry boots. It never runs GRUB code.

# grubcfg_entries <grub.cfg>: one line per menu entry, tab-separated:
#   E <index path> <title path> <id path> <search uuid> <linux path> <linux args> <initrd paths> <devicetree>
# Index and title paths are joined with ">", as GRUB's default and next_entry take them. Values GRUB would expand
# ($var) are left as written.
grubcfg_entries() {
  awk '
    function title(s,   q, r) {   # first quoted word after menuentry/submenu
      sub(/^[ \t]*(menuentry|submenu)[ \t]+/, "", s)
      q = substr(s, 1, 1)
      if (q == "\x27" || q == "\"") { s = substr(s, 2); r = index(s, q); return substr(s, 1, r - 1) }
      sub(/[ \t].*/, "", s); return s
    }
    function id(s,   m) {
      if (match(s, /(\$menuentry_id_option|--id)[ \t]+[\x27"]?[^\x27" \t{]+/)) {
        m = substr(s, RSTART, RLENGTH); sub(/^[^ \t]+[ \t]+[\x27"]?/, "", m); return m
      }
      return ""
    }
    function cmd(line, name,   s) {   # args of "name ..." as a command, also inside "if name ...; then"
      s = line
      sub(/^[ \t]*(if[ \t]+)?/, "", s)
      if (substr(s, 1, length(name) + 1) != name " " && substr(s, 1, length(name) + 1) != name "\t") return ""
      s = substr(s, length(name) + 2)
      sub(/;[ \t]*then.*$/, "", s); sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s)
      return s == "" ? " " : s
    }
    BEGIN { d = 0; cnt[0] = 0 }
    /^[ \t]*#/ { next }
    /^[ \t]*(menuentry|submenu)[ \t]/ && /\{[ \t]*$/ {
      k = ($1 == "submenu") ? "S" : "M"
      t = title($0); i = id($0)
      ix = cnt[d]++; d++; cnt[d] = 0; kind[d] = k
      ipath[d] = (d > 1 ? ipath[d-1] ">" : "") ix
      tpath[d] = (d > 1 ? tpath[d-1] ">" : "") t
      dpath[d] = (d > 1 ? dpath[d-1] ">" : "") i
      L[d] = ""; A[d] = ""; I[d] = ""; T[d] = ""; U[d] = ""
      next
    }
    /^[ \t]*function[ \t].*\{[ \t]*$/ { d++; cnt[d] = 0; kind[d] = "F"; next }
    /^[ \t]*\}[ \t]*$/ {
      if (d > 0) {
        if (kind[d] == "M") printf "E\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", ipath[d], tpath[d], dpath[d], U[d], L[d], A[d], I[d], T[d]
        d--
      }
      next
    }
    d > 0 && kind[d] == "M" {
      if ((s = cmd($0, "linux")) != "") { s2 = s; sub(/[ \t].*/, "", s2); L[d] = s2; a = s; if (index(a, " ")) { sub(/^[^ \t]+[ \t]+/, "", a) } else a = ""; A[d] = a }
      else if ((s = cmd($0, "initrd")) != "") I[d] = s
      else if ((s = cmd($0, "devicetree")) != "") T[d] = s
      else if ((s = cmd($0, "search")) != "" && match(s, /--fs-uuid/)) { u = s; sub(/.*[ \t]/, "", u); U[d] = u }
    }
  ' "$1"
}

# grubcfg_find <grub.cfg> <selector>: the entry lines that match a GRUB selector. Each ">"-separated part matches
# the entry (or submenu) at that level by number, title or id, as GRUB does.
grubcfg_find() {
  local cfg=$1 sel=$2
  grubcfg_entries "$cfg" | awk -F'\t' -v sel="$sel" '
    {
      n = split(sel, s, ">"); ni = split($2, ip, ">"); split($3, tp, ">"); split($4, dp, ">")
      if (n != ni) next
      for (k = 1; k <= n; k++) if (s[k] != ip[k] && s[k] != tp[k] && (dp[k] == "" || s[k] != dp[k])) next
      print
    }'
}

# grubenv_get <grubenv> <key>: a value from a GRUB environment block (plain key=value lines).
grubenv_get() {
  [ -f "$1" ] || return 0
  sed -n "s/^$2=//p" "$1" | tail -1
}
