#!/usr/bin/env bash
# hermes_check.sh — chẩn đoán CHỈ-ĐỌC cho Hermes Agent (macOS / Linux)
# Không cài gói, không gọi mạng, không đọc giá trị khóa/bí mật.
# Dùng: bash hermes_check.sh          (bản người đọc)
#       bash hermes_check.sh --json   (CHỈ một khối JSON ra stdout, hợp lệ cho jq)
# Mã thoát: 0 nếu chạy xong; khác 0 chỉ khi lỗi cú pháp/tham số.

set -u
JSON_MODE=0
for arg in "$@"; do
  case "$arg" in
    --json) JSON_MODE=1 ;;
    -h|--help)
      echo "Cách dùng: bash hermes_check.sh [--json]"
      echo "Chỉ đọc. Không in giá trị khóa API. Không gọi mạng ngoài lệnh cần thiết."
      exit 0 ;;
    *)
      echo "Tham số không hỗ trợ: $arg" >&2
      echo "Cách dùng: bash hermes_check.sh [--json]" >&2
      exit 2 ;;
  esac
done

TIMEOUT_DOCTOR=30
TMPBASE="${TMPDIR:-/tmp}"
TMPDIR_RUN=$(mktemp -d "${TMPBASE%/}/hermes_check.XXXXXX" 2>/dev/null || true)
if [ -z "${TMPDIR_RUN:-}" ] || [ ! -d "$TMPDIR_RUN" ]; then
  TMPDIR_RUN="${TMPBASE%/}"
fi
cleanup() { [ -n "${TMPDIR_RUN:-}" ] && rm -rf "$TMPDIR_RUN" 2>/dev/null || true; }
trap cleanup EXIT

# run_to <giây> <tệp_ra> <lệnh...> : chạy có hạn giờ, trả 124 nếu quá hạn
run_to() {
  local secs="$1" outfile="$2"; shift 2
  "$@" >"$outfile" 2>&1 &
  local pid=$! i=0
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$i" -ge "$secs" ]; then
      kill "$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      return 124
    fi
    sleep 1
    i=$((i + 1))
  done
  wait "$pid"
  return $?
}

json_esc() {
  local s="$1"
  s=${s//\\/\\\\}
  s=${s//\"/\\\"}
  s=${s//$'\n'/\\n}
  s=${s//$'\t'/\\t}
  s=${s//$'\r'/\\r}
  printf '%s' "$s"
}

# In an toàn khi pipe đóng sớm (broken pipe): không để bash in "write error: Broken pipe".
say() { printf '%s\n' "$*" 2>/dev/null || exit 0; }
indent() { printf '%s\n' "$1" 2>/dev/null | sed "s/^/$2/" 2>/dev/null || exit 0; }

# ---------- 1. Hệ điều hành / kiến trúc ----------
OS_NAME="$(uname -s 2>/dev/null || echo unknown)"
if [ "$OS_NAME" = "Darwin" ]; then
  OS_DETAIL="$(sw_vers -productName 2>/dev/null || echo macOS) $(sw_vers -productVersion 2>/dev/null || echo '?')"
elif [ "$OS_NAME" = "Linux" ]; then
  if [ -r /etc/os-release ]; then
    OS_DETAIL="$(. /etc/os-release 2>/dev/null; printf '%s' "${PRETTY_NAME:-Linux}")"
  else
    OS_DETAIL="Linux"
  fi
else
  OS_DETAIL="$OS_NAME"
fi
ARCH="$(uname -m 2>/dev/null || echo unknown)"

# ---------- 2. Công cụ ----------
find_tool() { command -v "$1" 2>/dev/null || true; }

PY3_PATH="$(find_tool python3)"
if [ -n "$PY3_PATH" ]; then
  PY3_VER="$(python3 --version 2>&1 | head -n 1)"
else
  PY3_VER="missing"
fi

NODE_PATH="$(find_tool node)"
if [ -n "$NODE_PATH" ]; then
  NODE_VER="$(node --version 2>&1 | head -n 1)"
else
  NODE_VER="missing"
fi

HERMES_PATH="$(find_tool hermes)"
if [ -n "$HERMES_PATH" ]; then
  run_to 15 "$TMPDIR_RUN/hermes_ver.txt" hermes --version || true
  HERMES_VER="$(head -n 1 "$TMPDIR_RUN/hermes_ver.txt" 2>/dev/null || echo 'khong doc duoc')"
  HERMES_VER_REST="$(sed -n '2,6p' "$TMPDIR_RUN/hermes_ver.txt" 2>/dev/null || true)"
else
  HERMES_VER="missing"
  HERMES_VER_REST=""
fi

# ---------- 3. hermes doctor (tóm tắt, timeout 30s) ----------
DOCTOR_STATUS="skipped (khong tim thay hermes)"
DOCTOR_SUMMARY=""
if [ -n "$HERMES_PATH" ]; then
  run_to "$TIMEOUT_DOCTOR" "$TMPDIR_RUN/doctor.txt" hermes doctor
  DOC_RC=$?
  if [ "$DOC_RC" -eq 124 ]; then
    DOCTOR_STATUS="timeout (qua ${TIMEOUT_DOCTOR}s, da dung tien trinh)"
    DOCTOR_SUMMARY="(khong co tom tat vi hermes doctor qua thoi gian)"
  else
    DOCTOR_STATUS="done (exit ${DOC_RC})"
    DOCTOR_SUMMARY="$(grep -E '^[[:space:]]*(◆|✓|✗|⚠|✔|✖)' "$TMPDIR_RUN/doctor.txt" 2>/dev/null | head -n 40 || true)"
    if [ -z "$DOCTOR_SUMMARY" ]; then
      DOCTOR_SUMMARY="$(sed -n '1,20p' "$TMPDIR_RUN/doctor.txt" 2>/dev/null || true)"
    fi
  fi
fi

# ---------- 4. Thư mục ~/.hermes ----------
if [ -d "$HOME/.hermes" ]; then
  HERMES_DIR_EXISTS="yes"
  HERMES_DIR_PATH="$HOME/.hermes"
else
  HERMES_DIR_EXISTS="no"
  HERMES_DIR_PATH="$HOME/.hermes"
fi

# ---------- 5. Biến môi trường provider: CHỈ TÊN, KHÔNG GIÁ TRỊ ----------
PROVIDER_VARS="OPENAI_API_KEY ANTHROPIC_API_KEY OPENROUTER_API_KEY NOUS_API_KEY DEEPSEEK_API_KEY GOOGLE_API_KEY GEMINI_API_KEY GROQ_API_KEY MISTRAL_API_KEY XAI_API_KEY TOGETHER_API_KEY AZURE_OPENAI_API_KEY HERMES_API_KEY"

ENV_FILE="$HOME/.hermes/.env"
ENV_FILE_NAMES=""
if [ -f "$ENV_FILE" ]; then
  # Chỉ lấy phần tên biến bên trái dấu '='. Không in, không lưu giá trị.
  ENV_FILE_NAMES="$(sed -n 's/^[[:space:]]*\(export[[:space:]][[:space:]]*\)\{0,1\}\([A-Za-z_][A-Za-z0-9_]*\)=.*/\2/p' "$ENV_FILE" 2>/dev/null | sort -u || true)"
fi

ENV_REPORT=""
ENV_COUNT_YES=0
for v in $PROVIDER_VARS; do
  present="no"
  if eval "[ \"\${${v}+x}\" = x ]"; then
    present="yes (env)"
  elif [ -n "$ENV_FILE_NAMES" ] && printf '%s\n' "$ENV_FILE_NAMES" | grep -qx "$v" 2>/dev/null; then
    present="yes (~/.hermes/.env)"
  fi
  [ "$present" = "no" ] || ENV_COUNT_YES=$((ENV_COUNT_YES + 1))
  ENV_REPORT="${ENV_REPORT}${v}: ${present}"$'\n'
done
ENV_REPORT="${ENV_REPORT%$'\n'}"

# ---------- 6. MCP server (đếm/lấy TÊN khóa, không đọc giá trị) ----------
MCP_STATUS="skipped"
MCP_NAMES=""
MCP_COUNT=0
CFG="$HOME/.hermes/config.yaml"
if [ -f "$CFG" ]; then
  MCP_NAMES="$(awk '
    /^mcp_servers:[[:space:]]*$/ { inblk=1; next }
    inblk && /^[^[:space:]#]/ { inblk=0 }
    inblk && /^  [A-Za-z0-9_.\"\047-]+:/ {
      line=$0
      sub(/^  /, "", line)
      sub(/:.*/, "", line)
      gsub(/["\047]/, "", line)
      print line
    }
  ' "$CFG" 2>/dev/null | head -n 50 || true)"
  if [ -n "$MCP_NAMES" ]; then
    MCP_COUNT="$(printf '%s\n' "$MCP_NAMES" | grep -c . || true)"
    MCP_STATUS="ok"
  else
    MCP_COUNT=0
    MCP_STATUS="ok (khong co muc nao)"
  fi
elif [ -d "$HOME/.hermes" ]; then
  MCP_STATUS="config.yaml not found"
else
  MCP_STATUS="~/.hermes not found"
fi

TIMESTAMP="$(date '+%Y-%m-%d %H:%M:%S %z' 2>/dev/null || echo unknown)"

# ---------- In bản người đọc (chỉ khi KHÔNG có --json) ----------
if [ "$JSON_MODE" -eq 0 ]; then
  say "=============================================="
  say " Hermes Check (chi doc) — $TIMESTAMP"
  say "=============================================="
  say ""
  say "[May]"
  say "  OS:        $OS_NAME / $OS_DETAIL"
  say "  Kien truc: $ARCH"
  say ""
  say "[Cong cu]"
  if [ -n "$PY3_PATH" ]; then
    say "  python3:   co ($PY3_PATH) — $PY3_VER"
  else
    say "  python3:   KHONG CO (can cho Hermes)"
  fi
  if [ -n "$NODE_PATH" ]; then
    say "  node:      co ($NODE_PATH) — $NODE_VER"
  else
    say "  node:      khong co (khong bat buoc cho Hermes)"
  fi
  if [ -n "$HERMES_PATH" ]; then
    say "  hermes:    co ($HERMES_PATH)"
    say "             $HERMES_VER"
    [ -n "$HERMES_VER_REST" ] && indent "$HERMES_VER_REST" "             "
  else
    say "  hermes:    KHONG CO trong PATH"
  fi
  say ""
  say "[hermes doctor]"
  say "  Trang thai: $DOCTOR_STATUS"
  if [ -n "$DOCTOR_SUMMARY" ]; then
    indent "$DOCTOR_SUMMARY" "  "
  fi
  say ""
  say "[Thu muc cau hinh]"
  say "  ~/.hermes: $HERMES_DIR_EXISTS ($HERMES_DIR_PATH)"
  say ""
  say "[Bien moi truong provider — chi ten + co/khong, KHONG in gia tri]"
  indent "$ENV_REPORT" "  "
  say "  Tong so co dat: $ENV_COUNT_YES"
  say ""
  say "[MCP server]"
  say "  Trang thai: $MCP_STATUS"
  if [ "$MCP_COUNT" -gt 0 ]; then
    say "  So luong:   $MCP_COUNT"
    indent "$MCP_NAMES" "  - "
  else
    say "  So luong:   0"
  fi
  say ""
  say "Ket thuc. Khong co gia tri khoa/bi mat nao duoc in hoac luu."
  say ""
fi

# ---------- Khối JSON ----------
if [ "$JSON_MODE" -eq 1 ]; then
  J_OS="$(json_esc "$OS_NAME")"
  J_OS_DETAIL="$(json_esc "$OS_DETAIL")"
  J_ARCH="$(json_esc "$ARCH")"
  J_PY_PATH="$(json_esc "$PY3_PATH")"
  J_PY_VER="$(json_esc "$PY3_VER")"
  J_NODE_PATH="$(json_esc "$NODE_PATH")"
  J_NODE_VER="$(json_esc "$NODE_VER")"
  J_HERMES_PATH="$(json_esc "$HERMES_PATH")"
  J_HERMES_VER="$(json_esc "$HERMES_VER")"
  J_DOCTOR_STATUS="$(json_esc "$DOCTOR_STATUS")"
  J_DOCTOR_SUMMARY="$(json_esc "$DOCTOR_SUMMARY")"
  J_HERMES_DIR="$(json_esc "$HERMES_DIR_EXISTS")"
  J_HERMES_DIR_PATH="$(json_esc "$HERMES_DIR_PATH")"
  J_MCP_STATUS="$(json_esc "$MCP_STATUS")"
  J_MCP_NAMES="$(json_esc "$MCP_NAMES")"
  J_TS="$(json_esc "$TIMESTAMP")"

  # Mảng biến môi trường (chỉ tên + trạng thái)
  J_ENV_ARRAY=""
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    name="${line%%:*}"
    state="${line#*: }"
    state="${state# }"
    J_ENV_ARRAY="${J_ENV_ARRAY}    {\"name\": \"$(json_esc "$name")\", \"present\": \"$(json_esc "$state")\"},"$'\n'
  done <<EOF
$ENV_REPORT
EOF
  J_ENV_ARRAY="$(printf '%s' "$J_ENV_ARRAY" | sed '$ s/,$//')"

  # Mảng tên MCP
  J_MCP_ARRAY=""
  if [ -n "$MCP_NAMES" ]; then
    while IFS= read -r mname; do
      [ -z "$mname" ] && continue
      J_MCP_ARRAY="${J_MCP_ARRAY}    \"$(json_esc "$mname")\","$'\n'
    done <<EOF
$MCP_NAMES
EOF
    J_MCP_ARRAY="$(printf '%s' "$J_MCP_ARRAY" | sed '$ s/,$//')"
  fi

  say "{"
  say "  \"timestamp\": \"$J_TS\","
  say "  \"os\": \"$J_OS\","
  say "  \"os_detail\": \"$J_OS_DETAIL\","
  say "  \"arch\": \"$J_ARCH\","
  say "  \"python3\": {\"path\": \"$J_PY_PATH\", \"version\": \"$J_PY_VER\"},"
  say "  \"node\": {\"path\": \"$J_NODE_PATH\", \"version\": \"$J_NODE_VER\"},"
  say "  \"hermes\": {\"path\": \"$J_HERMES_PATH\", \"version\": \"$J_HERMES_VER\"},"
  say "  \"doctor\": {\"status\": \"$J_DOCTOR_STATUS\", \"summary\": \"$J_DOCTOR_SUMMARY\"},"
  say "  \"hermes_dir\": {\"path\": \"$J_HERMES_DIR_PATH\", \"exists\": \"$J_HERMES_DIR\"},"
  say "  \"provider_env\": ["
  if [ -n "$J_ENV_ARRAY" ]; then say "$J_ENV_ARRAY"; fi
  say "  ],"
  say "  \"mcp\": {\"status\": \"$J_MCP_STATUS\", \"count\": $MCP_COUNT, \"names\": ["
  if [ -n "$J_MCP_ARRAY" ]; then say "$J_MCP_ARRAY"; fi
  say "  ]}"
  say "}"
fi

exit 0
