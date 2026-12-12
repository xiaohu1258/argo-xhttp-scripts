#!/bin/sh
# install-alpine.sh v2.3.2（Alpine 版 · 生成器 V2.3.0 · 默认 Trojan-XHTTP，只生成 h3 链接；VLESS 靠 XPROTO 环境变量切换）
# 本文件托管在 GitHub 公开仓库 xiaohu1258/argo-xhttp-scripts，本身不含任何域名、Token、UUID 或口令；
# 全部参数从环境变量读取（ARGO_DOMAIN、ARGO_AUTH、ARGO_PORT、XPROTO 等）。
# 机器自下载地址：https://raw.githubusercontent.com/xiaohu1258/argo-xhttp-scripts/main/install-alpine.sh
# 用法：先 export 参数（生成器短命令已调好），再 sh install-alpine.sh；缺必填变量会点名报错退出。
# Alpine 默认只有 ash/sh：先 apk 装好 Bash，再用 Bash 重新执行本脚本跑安装主体。
if [ -z "${BASH_VERSION:-}" ]; then
  if ! command -v bash >/dev/null 2>&1; then
    apk add --no-cache bash || { echo "[错误] Bash 安装失败：请确认以 root 运行、网络与 apk 源可用，然后重新运行" >&2; exit 1; }
  fi
  exec bash "$0" "$@"
fi
set -euo pipefail
# 必填变量先查（V1.9 托管脚本）：参数全从环境变量读，脚本本身不含任何域名/Token/口令；
# 缺哪个就点名报错退出，不要装到一半才发现。生成器下载的脚本已内嵌 export 参数。
_missing=""
[ -n "${ARGO_DOMAIN:-}" ] || _missing="$_missing ARGO_DOMAIN"
[ -n "${ARGO_AUTH:-}" ] || _missing="$_missing ARGO_AUTH"
if [ -n "$_missing" ]; then echo "[错误] 缺少必填环境变量:$_missing。请用生成器短命令（先 export 参数再自下载脚本）运行，或手动 export 参数后重跑" >&2; exit 1; fi
UPSTREAM_BASE="https://raw.githubusercontent.com/eishare/Node.js/main/1.%20Argo%20XHTTP%2BTUIC"
INSTALL_DIR="${INSTALL_DIR:-/opt/eishare-argo-xhttp-tuic}"
[ "$(id -u)" -eq 0 ] || { echo "[错误] 须用 root 运行" >&2; exit 1; }
OS_ID="$(grep -E '^ID=' /etc/os-release 2>/dev/null | head -n 1 | cut -d= -f2 | tr -d '"')"
[ "$OS_ID" = "alpine" ] || { echo "[错误] 此命令为 Alpine 版，当前系统：${OS_ID:-未知}。Debian/Ubuntu 请在生成器里切换系统后重新生成" >&2; exit 1; }
OS_VER="$(grep -E '^VERSION_ID=' /etc/os-release 2>/dev/null | head -n 1 | cut -d= -f2 | tr -d '"')"
OS_MAJOR="$(printf '%s' "$OS_VER" | cut -d. -f1)"; OS_MINOR="$(printf '%s' "$OS_VER" | cut -d. -f2)"
case "$OS_MAJOR" in ''|*[!0-9]*) OS_MAJOR=0;; esac
case "$OS_MINOR" in ''|*[!0-9]*) OS_MINOR=0;; esac
if [ "$OS_MAJOR" -lt 3 ] || { [ "$OS_MAJOR" -eq 3 ] && [ "$OS_MINOR" -lt 19 ]; }; then echo "[错误] 需要 Alpine 3.19+（自带 Node 20+），当前：${OS_VER:-未知}，请先升级系统" >&2; exit 1; fi
case "$(uname -m)" in x86_64|aarch64) ;; *) echo "[错误] 只支持 amd64/arm64" >&2; exit 1;; esac
[ -n "${ARGO_DOMAIN:-}" ] || { echo "[错误] 缺少 ARGO_DOMAIN" >&2; exit 1; }
[ -n "${ARGO_AUTH:-}" ] || { echo "[错误] 缺少 ARGO_AUTH" >&2; exit 1; }
case "$ARGO_DOMAIN" in *.*) ;; *) echo "[错误] ARGO_DOMAIN 须为带点的域名" >&2; exit 1;; esac
[ "${#ARGO_AUTH}" -gt 30 ] || { echo "[错误] ARGO_AUTH 长度须 > 30" >&2; exit 1; }
if printf '%s' "$ARGO_AUTH" | grep -qE '[^A-Za-z0-9._~+/@=-]'; then echo "[错误] ARGO_AUTH 含非法字符（空格/引号/$ 等）" >&2; exit 1; fi
ARGO_PORT="${ARGO_PORT:-8001}"; ARGO_PROTOCOL="${ARGO_PROTOCOL:-quic}"; ARGO_CONNECTIONS="${ARGO_CONNECTIONS:-1}"
CFIP="${CFIP:-www.teamviewer.com}"; CFPORT="${CFPORT:-443}"
WATCHDOG="${WATCHDOG:-1}"; WATCHDOG_FAIL_LIMIT="${WATCHDOG_FAIL_LIMIT:-2}"
XPROTO="${XPROTO:-trojan}"; SERVICE_MODE="nohup"  # XPROTO: XHTTP 线协议（vless/trojan），由生成器 export 传入，供 links.txt 校验用
case "$XPROTO" in vless|trojan) ;; *) echo "[错误] XPROTO 只认 vless/trojan，当前：$XPROTO" >&2; exit 1;; esac
EGRESS_IP="${EGRESS_IP:-4}"
case "$EGRESS_IP" in 4|6) ;; *) echo "[错误] EGRESS_IP 只认 4/6，当前：$EGRESS_IP" >&2; exit 1;; esac
case "${TARGET_OS:-alpine}" in alpine) ;; *) echo "[错误] TARGET_OS=${TARGET_OS} 与本脚本（alpine 版）不一致，请在生成器里选对系统后重新生成" >&2; exit 1;; esac
# 内存档位提醒（V1.8）：上游 start.sh 读 cgroup 上限（v2 memory.max / v1
# memory.limit_in_bytes）决定 Node 堆档位。隔离实测宿主机明明 8GB，cgroup 上限
# 128MB 时 start.sh 打印「检测到系统/容器内存: 128MB | Node.js 堆上限设为: 18MB」，
# 与线上 Alpine 122MB 现象同源。安装开始把宿主机总内存与 cgroup 上限两个数都
# 打印出来，相差悬殊时明说，不静默压堆；不改上游档位算法本身。
print_memory_info() {
  _host_mb=0; _host_kb=0; _cg_mb=0; _cg_raw=""
  if [ -r /proc/meminfo ]; then
    _host_kb="$(awk '/^MemTotal:/{print $2; exit}' /proc/meminfo 2>/dev/null || echo 0)"
    case "$_host_kb" in ''|*[!0-9]*) _host_kb=0;; esac
    _host_mb=$((_host_kb / 1024))
  fi
  if [ -r /sys/fs/cgroup/memory.max ]; then
    _cg_raw="$(cat /sys/fs/cgroup/memory.max 2>/dev/null || echo '')"
  elif [ -r /sys/fs/cgroup/memory/memory.limit_in_bytes ]; then
    _cg_raw="$(cat /sys/fs/cgroup/memory/memory.limit_in_bytes 2>/dev/null || echo '')"
  fi
  case "$_cg_raw" in
    ''|max|*[!0-9]*) _cg_mb=0 ;;
    *) if [ "$_cg_raw" -gt 1125899906842624 ]; then _cg_mb=0; else _cg_mb=$((_cg_raw / 1048576)); fi ;;
  esac
  if [ "$_cg_mb" -gt 0 ]; then
    echo "[信息] 宿主机总内存: ${_host_mb}MB | cgroup 内存上限: ${_cg_mb}MB"
    if [ "$_host_mb" -gt 0 ] && [ $((_cg_mb * 2)) -lt "$_host_mb" ]; then
      echo "[警告] cgroup 上限远小于宿主机总内存，Node 堆上限按 cgroup 档位设，属容器限制而非机器内存不足（start.sh 读 cgroup 上限决定 Node 堆档位；看到堆上限很小先看这个数，不要以为机器只有这么多内存）" >&2
    fi
  else
    echo "[信息] 宿主机总内存: ${_host_mb}MB | cgroup 内存上限: 未设置/无限制（Node 堆档位按宿主机内存设）"
  fi
}
print_memory_info
case "$ARGO_PROTOCOL" in quic|http2) ;; *) echo "[错误] ARGO_PROTOCOL 只认 quic/http2" >&2; exit 1;; esac
case "$WATCHDOG" in 0|1) ;; *) echo "[错误] WATCHDOG 只认 0/1" >&2; exit 1;; esac
for p in "$ARGO_PORT" "$CFPORT" "$ARGO_CONNECTIONS" "$WATCHDOG_FAIL_LIMIT"; do case "$p" in ''|*[!0-9]*) echo "[错误] 端口/连接数/阈值须为数字：$p" >&2; exit 1;; esac; done
[ "$ARGO_PORT" -ge 1 ] && [ "$ARGO_PORT" -le 65535 ] || { echo "[错误] ARGO_PORT 超出 1-65535" >&2; exit 1; }
# 端口冲突校验（V1.7）：TUIC_PORT / DIRECT_PORT 是上游 TUIC 直连的 UDP 端口
# （上游 DIRECT_PORT 优先、TUIC_PORT 兜底，只监听一个并生成一条 tuic:// 链接）。
# 与 ARGO_PORT 回源端口号相同直接报错；TUIC 与 DIRECT 都填且不同时，TUIC_PORT
# 会被上游忽略，只警告不中断（按 DIRECT_PORT 生效）。
TUIC_PORT="${TUIC_PORT:-}"; DIRECT_PORT="${DIRECT_PORT:-}"
for p in "$TUIC_PORT" "$DIRECT_PORT"; do
  case "$p" in '') ;; *[!0-9]*) echo "[错误] TUIC_PORT/DIRECT_PORT 须为数字：$p" >&2; exit 1;; esac
  if [ -n "$p" ] && { [ "$p" -lt 1 ] || [ "$p" -gt 65535 ]; }; then echo "[错误] TUIC_PORT/DIRECT_PORT 超出 1-65535：$p" >&2; exit 1; fi
done
if [ -n "$TUIC_PORT" ] && [ "$TUIC_PORT" -eq "$ARGO_PORT" ]; then echo "[错误] TUIC_PORT 与 ARGO_PORT 相同（$ARGO_PORT），请改一个" >&2; exit 1; fi
if [ -n "$DIRECT_PORT" ] && [ "$DIRECT_PORT" -eq "$ARGO_PORT" ]; then echo "[错误] DIRECT_PORT 与 ARGO_PORT 相同（$ARGO_PORT），请改一个" >&2; exit 1; fi
if [ -n "$TUIC_PORT" ] && [ -n "$DIRECT_PORT" ] && [ "$TUIC_PORT" -ne "$DIRECT_PORT" ]; then echo "[警告] TUIC_PORT=$TUIC_PORT 与 DIRECT_PORT=$DIRECT_PORT 不同：上游 DIRECT_PORT 优先，TUIC_PORT 会被忽略，只监听 DIRECT_PORT 并生成一条 TUIC 链接" >&2; fi
# ---- 校验 / 自检函数 ----
# 首行 shebang 校验：2026-12-11 真机上旧模板生成的 /etc/init.d/eishare-argo 首行是空行、
# 第二行才是 #!/sbin/openrc-run，shebang 不在文件头导致 rc-service 报 Exec format error，
# 安装器在起服务那步退出，后续 cron 看门狗与订阅都没走到。写完脚本类文件后都过一遍：
# 空行开头先用 sed 删掉首行空行再校验，仍不是 shebang 就大声报错退出，不要继续往下装。
check_shebang() {
  if [ -z "$(head -n 1 "$1" 2>/dev/null)" ]; then sed -i '1d' "$1"; fi
  case "$(head -n 1 "$1" 2>/dev/null)" in
    '#!'*) ;;
    *) echo "[错误] $1 首行不是 shebang（空行/格式错误会导致 Exec format error），安装中止，请勿继续" >&2; exit 1 ;;
  esac
}
# cloudflared 是否已连上边缘：看 install.log（OpenRC/nohup）或 journal（Debian systemd，只看本次安装开始之后）
edge_connected() {
  if [ -f "$INSTALL_DIR/install.log" ] && grep -q '已连接边缘节点' "$INSTALL_DIR/install.log" 2>/dev/null; then return 0; fi
  if command -v journalctl >/dev/null 2>&1; then
    journalctl -u eishare-argo --no-pager --since "@${INSTALL_START_TS:-0}" 2>/dev/null | grep -q '已连接边缘节点'
    return $?
  fi
  return 1
}
service_alive_check() {
  case "$SERVICE_MODE" in
    systemd) systemctl is-active --quiet eishare-argo ;;
    openrc) rc-service eishare-argo status >/dev/null 2>&1 ;;
    *) if [ -f "$INSTALL_DIR/nohup.pid" ]; then _p="$(cat "$INSTALL_DIR/nohup.pid" 2>/dev/null || echo '')"; case "$_p" in ''|*[!0-9]*) return 1;; esac; kill -0 "$_p" 2>/dev/null; else return 1; fi ;;
  esac
}
UDP_CHECK_TOOL="none"
udp_listening() {
  if command -v ss >/dev/null 2>&1; then
    UDP_CHECK_TOOL="ss"
    ss -lun 2>/dev/null | grep -qE "[:.]$1[[:space:]]"
    return $?
  fi
  if command -v netstat >/dev/null 2>&1; then
    UDP_CHECK_TOOL="netstat"
    netstat -lun 2>/dev/null | grep -qE "[:.]$1[[:space:]]"
    return $?
  fi
  UDP_CHECK_TOOL="none"
  return 1
}
# ---- V1.8：Xray 等待复查 / 边缘必过 / 不开 TUIC 凭据文件清理 ----
# 等待上限可用环境变量覆盖（仅安装器自身，默认值即正常安装行为）：
XRAY_WAIT_LIMIT="${EISHARE_XRAY_WAIT_LIMIT:-90}"
EDGE_WAIT_LIMIT="${EISHARE_EDGE_WAIT_LIMIT:-30}"
case "$XRAY_WAIT_LIMIT" in ''|*[!0-9]*) XRAY_WAIT_LIMIT=90;; esac
case "$EDGE_WAIT_LIMIT" in ''|*[!0-9]*) EDGE_WAIT_LIMIT=30;; esac
tcp_listening() {
  (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null
}
# Xray 首次启动 socket hang up 必现（隔离实测四组全部复现）：第一次启动先报一次
# 「[错误] Xray 启动失败: socket hang up，5秒后重试...」，随后重试成功并监听。
# 不要把第一次这条报错当成安装失败：等回源端口真正监听上再判成功，
# 只有连续重试、等满上限仍不监听才判失败（由结尾统一报错退出）。
wait_xray_listening() {
  echo "[信息] 等待 Xray 监听回源端口 127.0.0.1:$ARGO_PORT（最长 ${XRAY_WAIT_LIMIT} 秒）…首次启动出现一次 socket hang up 后重试成功是已知 transient 现象，不是安装失败，安装器只以端口是否真正监听为准。"
  _xwaited=0
  while [ "$_xwaited" -lt "$XRAY_WAIT_LIMIT" ]; do
    if tcp_listening "$ARGO_PORT"; then
      echo "[信息] Xray 已监听回源端口 127.0.0.1:$ARGO_PORT（若日志里先出现一次 socket hang up 后重试成功，是已知 transient 现象，不是安装失败）"
      return 0
    fi
    sleep 2; _xwaited=$((_xwaited + 2))
  done
  if tcp_listening "$ARGO_PORT"; then
    echo "[信息] Xray 已监听回源端口 127.0.0.1:$ARGO_PORT（若日志里先出现一次 socket hang up 后重试成功，是已知 transient 现象，不是安装失败）"
    return 0
  fi
  echo "[错误] 等了 ${XRAY_WAIT_LIMIT} 秒 Xray 仍未监听回源端口 127.0.0.1:$ARGO_PORT：首次 socket hang up 本身不是安装失败，但连续重试仍不监听就是真失败。请查 $INSTALL_DIR/install.log（Debian systemd 另看 journalctl -u eishare-argo），确认 $INSTALL_DIR/.tmp/web 已下载、$ARGO_PORT 未被别的进程占用" >&2
  return 1
}
# 不开 TUIC 仍写种子派生凭据文件（隔离实测）：上游 index.js 在未传 UUID /
# TUIC_PASSWORD 时按种子（MACHINE_SEED 或主机名）派生并写 .tmp/uuid.txt 与
# .tmp/tuic_password.txt。服务起来、订阅生成后按协议与 TUIC 开关处理：
#   Trojan 且不开 TUIC：两者都用不上，删 uuid.txt 与 tuic_password.txt；
#   VLESS 且不开 TUIC：只删 tuic_password.txt，UUID 仍是 VLESS 凭据、不能删。
# 只删「本次未手动传值、且文件内容与种子派生值完全一致」的那份；用户手动传了
# UUID/TUIC 密码时其持久化文件不删；内容对不上、判断不准时只警告不删除。
cleanup_seed_credentials() {
  CRED_CLEANUP_MSG=""
  if [ -n "${TUIC_UDP_PORT:-}" ]; then return 0; fi
  _seed="${MACHINE_SEED:-}"
  if [ -z "$_seed" ]; then _seed="$(hostname 2>/dev/null || cat /proc/sys/kernel/hostname 2>/dev/null || echo fixed-seed)"; fi
  _seed_vals="$(SEED="$_seed" python3 - <<'SEED_PY_EOF' 2>/dev/null || true
import hashlib, os
s = os.environ.get("SEED") or "fixed-seed"
h = hashlib.md5((s + "-uuid").encode()).hexdigest()
print("%s-%s-4%s-%02x%s-%s" % (h[:8], h[8:12], h[13:16], (int(h[16:18], 16) & 0x3f | 0x80), h[18:20], h[20:32]))
print(hashlib.sha256((s + "-tuic").encode()).hexdigest()[:32])
SEED_PY_EOF
)"
  _seed_uuid="$(printf '%s\n' "$_seed_vals" | sed -n '1p')"
  _seed_tuic="$(printf '%s\n' "$_seed_vals" | sed -n '2p')"
  _uuid_file="$INSTALL_DIR/.tmp/uuid.txt"
  _tuic_file="$INSTALL_DIR/.tmp/tuic_password.txt"
  # --- TUIC 密码文件：两种协议不开 TUIC 都用不上 ---
  if [ -f "$_tuic_file" ]; then
    _cur="$(tr -d '[:space:]' < "$_tuic_file" 2>/dev/null || echo '')"
    if [ "${USER_TUIC_PASSWORD_PASSED:-0}" = "1" ]; then
      echo "[警告] 未开 TUIC，但你本次手动传了 TUIC_PASSWORD，保留 .tmp/tuic_password.txt 不删（手动传入凭据的持久化文件不自动删除）；它不是本次种子派生的那份，不要误当 TUIC 在用" >&2
      CRED_CLEANUP_MSG="未开 TUIC，.tmp/tuic_password.txt 因本次手动传了 TUIC_PASSWORD 而保留未删"
    elif [ -n "$_seed_tuic" ] && [ "$_cur" = "$_seed_tuic" ]; then
      rm -f "$_tuic_file"
      echo "[信息] 未开 TUIC，已删除种子派生的 .tmp/tuic_password.txt（本次未传 TUIC_PASSWORD，该文件用不上）"
      CRED_CLEANUP_MSG="未开 TUIC，种子派生的 .tmp/tuic_password.txt 已删"
    else
      echo "[警告] 未开 TUIC 但 .tmp 里有种子派生的凭据文件，不要拿去用（.tmp/tuic_password.txt 内容与种子派生值对不上、判断不准，未自动删除，请手动核对）" >&2
      CRED_CLEANUP_MSG="未开 TUIC，.tmp/tuic_password.txt 判断不准未删（只警告，不要拿去用）"
    fi
  else
    echo "[信息] 未开 TUIC，.tmp/tuic_password.txt 不存在，无需删除"
    CRED_CLEANUP_MSG="未开 TUIC，.tmp/tuic_password.txt 不存在，无需删除"
  fi
  # --- UUID 文件：Trojan 不开 TUIC 用不上；VLESS 仍在使用、绝不删 ---
  if [ "${XPROTO:-trojan}" = "trojan" ]; then
    if [ -f "$_uuid_file" ]; then
      _cur="$(tr -d '[:space:]' < "$_uuid_file" 2>/dev/null || echo '')"
      if [ "${USER_UUID_PASSED:-0}" = "1" ]; then
        echo "[警告] Trojan 且未开 TUIC，但你本次手动传了 UUID，保留 .tmp/uuid.txt 不删（手动传入凭据的持久化文件不自动删除）" >&2
        CRED_CLEANUP_MSG="$CRED_CLEANUP_MSG；.tmp/uuid.txt 因本次手动传了 UUID 而保留未删"
      elif [ -n "$_seed_uuid" ] && [ "$_cur" = "$_seed_uuid" ]; then
        rm -f "$_uuid_file"
        echo "[信息] Trojan 且未开 TUIC，已删除种子派生的 .tmp/uuid.txt 与 .tmp/tuic_password.txt（两者都用不上；本次未传 UUID）"
        CRED_CLEANUP_MSG="$CRED_CLEANUP_MSG；种子派生的 .tmp/uuid.txt 已删（Trojan 且未开 TUIC，两者都用不上）"
      else
        echo "[警告] 未开 TUIC 但 .tmp 里有种子派生的凭据文件，不要拿去用（.tmp/uuid.txt 内容与种子派生值对不上、判断不准，未自动删除，请手动核对）" >&2
        CRED_CLEANUP_MSG="$CRED_CLEANUP_MSG；.tmp/uuid.txt 判断不准未删（只警告，不要拿去用）"
      fi
    else
      echo "[信息] Trojan 且未开 TUIC，.tmp/uuid.txt 不存在，无需删除（.tmp/tuic_password.txt 处理见上）"
      CRED_CLEANUP_MSG="$CRED_CLEANUP_MSG；.tmp/uuid.txt 不存在，无需删除"
    fi
  else
    echo "[信息] VLESS 且未开 TUIC：TUIC 密码文件处理见上；.tmp/uuid.txt 未删，UUID 仍是 VLESS 的凭据、仍在使用"
    CRED_CLEANUP_MSG="$CRED_CLEANUP_MSG；.tmp/uuid.txt 未删，UUID 仍在使用"
  fi
}
NEED_DEPS=0
for c in bash curl tar python3 openssl; do command -v "$c" >/dev/null 2>&1 || NEED_DEPS=1; done
NODE_OK=0
if command -v node >/dev/null 2>&1; then M="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"; case "$M" in ''|*[!0-9]*) M=0;; esac; [ "$M" -ge 20 ] && NODE_OK=1; fi
if [ "$NEED_DEPS" = "1" ] || [ "$NODE_OK" = "0" ]; then apk add --no-cache bash curl tar python3 openssl ca-certificates nodejs; fi
apk add --no-cache gcompat >/dev/null 2>&1 || true
command -v node >/dev/null || { echo "[错误] Node.js 安装失败" >&2; exit 1; }
M="$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)"; case "$M" in ''|*[!0-9]*) M=0;; esac
[ "$M" -ge 20 ] || { echo "[错误] Node 版本过低（当前大版本 $M，需要 20+），请升级 Alpine 到 3.19+" >&2; exit 1; }
mkdir -p "$INSTALL_DIR"
curl -fsSL --retry 2 --max-time 120 "$UPSTREAM_BASE/index.js" -o "$INSTALL_DIR/index.js"
curl -fsSL --retry 2 --max-time 120 "$UPSTREAM_BASE/start.sh" -o "$INSTALL_DIR/start.sh"
curl -fsSL --retry 2 --max-time 120 "$UPSTREAM_BASE/package.json" -o "$INSTALL_DIR/package.json"
[ -s "$INSTALL_DIR/index.js" ] && [ -s "$INSTALL_DIR/start.sh" ] && [ -s "$INSTALL_DIR/package.json" ] || { echo "[错误] 上游文件下载不完整" >&2; exit 1; }
node --check "$INSTALL_DIR/index.js" && bash -n "$INSTALL_DIR/start.sh" || { echo "[错误] 上游文件语法校验失败" >&2; exit 1; }
if [ "$XPROTO" = "trojan" ]; then
# Trojan 变体（V1.9 起靠 XPROTO 分支，VLESS 跳过）：启动服务前把上游 index.js 就地改成
# Trojan 线（XHTTP + Argo，只生成 h3 链接，TUIC 不动）。内嵌 Node 补丁做 3 处锚点替换，
# 任一锚点找不到就报错退出；替换完再跑 node --check。pkill 补丁紧随其后（两线共用）。
node - "$INSTALL_DIR/index.js" <<'PATCH_EOF'
// Trojan 变体补丁：把上游 index.js 就地改成 Trojan 线（3 处锚点替换；
// pkill 只杀自家子进程的补丁 VLESS / Trojan 共用，由安装主体另行打，见主体里的 PKILL_PATCH）。
// 任一锚点找不到（或出现多次）就报错退出，绝不装出半成品；改完由安装脚本再跑 node --check。
"use strict";
const fs = require("fs");
const file = process.argv[2];
let src = fs.readFileSync(file, "utf8");
function replaceOnce(label, anchor, replacement) {
  const i = src.indexOf(anchor);
  if (i === -1) {
    console.error("[错误] Trojan 补丁锚点未找到：" + label + "，上游 index.js 可能已改版，安装中止");
    process.exit(1);
  }
  if (src.indexOf(anchor, i + anchor.length) !== -1) {
    console.error("[错误] Trojan 补丁锚点出现多次：" + label + "，安装中止");
    process.exit(1);
  }
  src = src.slice(0, i) + replacement + src.slice(i + anchor.length);
  console.log("[信息] Trojan 补丁命中：" + label);
}
// [1] UUID 块后插入 TROJAN_PASSWORD 解析（环境变量优先，空值读 .tmp/trojan_password.txt，
//     再无则真随机生成 32 位 hex 并写文件持久化）；XHTTP path 改用口令。UUID 保留供 TUIC 用。
replaceOnce("[1] TROJAN_PASSWORD 解析 + XHTTP path",
  'UUID = UUID.toLowerCase();\n\nconst XHTTP_PATH = `/${UUID}-xhttp`;',
  'UUID = UUID.toLowerCase();\n\n'
  + 'const trojanPwdFilePath = path.join(FILE_PATH, "trojan_password.txt");\n'
  + 'let TROJAN_PASSWORD = (process.env.TROJAN_PASSWORD || "").trim();\n'
  + 'if (!TROJAN_PASSWORD && fs.existsSync(trojanPwdFilePath)) {\n'
  + '  TROJAN_PASSWORD = fs.readFileSync(trojanPwdFilePath, "utf-8").trim();\n'
  + '}\n'
  + 'if (!TROJAN_PASSWORD) {\n'
  + '  TROJAN_PASSWORD = crypto.randomBytes(16).toString("hex");\n'
  + '  try {\n'
  + '    fs.writeFileSync(trojanPwdFilePath, TROJAN_PASSWORD, "utf-8");\n'
  + '  } catch (e) {}\n'
  + '}\n'
  + '\n'
  + 'const XHTTP_PATH = `/${TROJAN_PASSWORD}-xhttp`;');
// [2] Xray 入站改 Trojan 密码认证；streamSettings（xhttp / mode auto）不动。
replaceOnce("[2] Xray 入站改 Trojan",
  '          protocol: "vless",\n          settings: { clients: [{ id: UUID }], decryption: "none" },',
  '          protocol: "trojan",\n          settings: { clients: [{ password: TROJAN_PASSWORD }] },');
// [3] 订阅链接改 trojan:// 且只保留 h3 一条（h2 全局移除；TUIC 链接不动，
//     sub.txt 仍只取中间一行 Base64）。锚点扩到含两条 push 共四行。
replaceOnce("[3] 订阅链接改 Trojan 只留 h3",
  '    const argoLinkH2 = `vless://${UUID}@${CFIP}:${CFPORT}?encryption=none&security=tls&alpn=h2&sni=${domainTrim}&fp=chrome&type=xhttp&mode=auto&host=${domainTrim}&path=${encodeURIComponent(XHTTP_PATH)}#h2_argo_easyshare`;\nconst argoLinkH3 = `vless://${UUID}@${CFIP}:${CFPORT}?encryption=none&security=tls&alpn=h3&sni=${domainTrim}&fp=chrome&type=xhttp&mode=auto&host=${domainTrim}&path=${encodeURIComponent(XHTTP_PATH)}#h3_argo_easyshare`;\nglobalLinks.push(argoLinkH2);\nglobalLinks.push(argoLinkH3);',
  '    const argoLinkH3 = `trojan://${TROJAN_PASSWORD}@${CFIP}:${CFPORT}?encryption=none&security=tls&alpn=h3&sni=${domainTrim}&fp=chrome&type=xhttp&mode=auto&host=${domainTrim}&path=${encodeURIComponent(XHTTP_PATH)}#h3_argo_eishare`;\nglobalLinks.push(argoLinkH3);');
// 残留检查只认关键残留：vless:// 订阅链接或 Xray 入站 protocol: "vless"。
// 上游注释/日志里出现 vless 这个词本身不算残留，不误杀（关键锚点替换失败
// 已由上面 replaceOnce 直接报错退出）。
if (/vless:\/\//i.test(src) || /protocol:\s*["']vless["']/i.test(src) || /alpn=h2|argoLinkH2/.test(src)) {
  console.error("[错误] Trojan 补丁后仍残留 vless:// 链接、入站 protocol vless 或 h2 链接，安装中止");
  process.exit(1);
}
fs.writeFileSync(file, src, "utf8");
console.log("[信息] Trojan 补丁完成：3 处替换全部命中，index.js 已改成 Trojan 变体");
PATCH_EOF
node --check "$INSTALL_DIR/index.js" || { echo "[错误] Trojan 补丁后 index.js 语法校验失败" >&2; exit 1; }
else
# VLESS 线同样只保留 h3（h2 全局移除）：去掉 h2 链接定义与 push，只留 vless h3 一条。
node - "$INSTALL_DIR/index.js" <<'H3_PATCH_EOF'
"use strict";
const fs = require("fs");
const file = process.argv[2];
let src = fs.readFileSync(file, "utf8");
const anchor = '    const argoLinkH2 = `vless://${UUID}@${CFIP}:${CFPORT}?encryption=none&security=tls&alpn=h2&sni=${domainTrim}&fp=chrome&type=xhttp&mode=auto&host=${domainTrim}&path=${encodeURIComponent(XHTTP_PATH)}#h2_argo_easyshare`;\nconst argoLinkH3 = `vless://${UUID}@${CFIP}:${CFPORT}?encryption=none&security=tls&alpn=h3&sni=${domainTrim}&fp=chrome&type=xhttp&mode=auto&host=${domainTrim}&path=${encodeURIComponent(XHTTP_PATH)}#h3_argo_easyshare`;\nglobalLinks.push(argoLinkH2);\nglobalLinks.push(argoLinkH3);';
const replacement = '    const argoLinkH3 = `vless://${UUID}@${CFIP}:${CFPORT}?encryption=none&security=tls&alpn=h3&sni=${domainTrim}&fp=chrome&type=xhttp&mode=auto&host=${domainTrim}&path=${encodeURIComponent(XHTTP_PATH)}#h3_argo_easyshare`;\nglobalLinks.push(argoLinkH3);';
const i = src.indexOf(anchor);
if (i === -1) {
  console.error("[错误] VLESS h3 补丁锚点未找到，上游 index.js 可能已改版，安装中止");
  process.exit(1);
}
if (src.indexOf(anchor, i + anchor.length) !== -1) {
  console.error("[错误] VLESS h3 补丁锚点出现多次，安装中止");
  process.exit(1);
}
src = src.slice(0, i) + replacement + src.slice(i + anchor.length);
if (/alpn=h2|argoLinkH2/.test(src)) {
  console.error("[错误] VLESS h3 补丁后仍残留 h2 链接，安装中止");
  process.exit(1);
}
fs.writeFileSync(file, src, "utf8");
console.log("[信息] VLESS h3 补丁命中：只保留 h3 一条链接");
H3_PATCH_EOF
node --check "$INSTALL_DIR/index.js" || { echo "[错误] VLESS h3 补丁后 index.js 语法校验失败" >&2; exit 1; }
fi
# pkill 误杀补丁（VLESS 与备用线都打）：上游 index.js 启动时按命令行全文
# pkill -9 -f sing-box || pkill -9 -f xray || pkill -9 -f cloudflared，2026-12-11 真机上
# 把同机 singbox-lite 的 /usr/local/bin/sing-box 与 supervise-daemon 一起杀掉了。
# 改为只杀自家 .tmp 子进程（锚定 .tmp/singbox、.tmp/web、.tmp/bot）；用 [.] 括号写法
# 避免 pkill 匹配到执行它自己的 sh 而自杀，三条用分号分隔保证全部执行。
# 锚点找不到就报错退出，替换完跑 node --check 再继续。
node - "$INSTALL_DIR/index.js" <<'PKILL_PATCH_EOF'
"use strict";
const fs = require("fs");
const file = process.argv[2];
let src = fs.readFileSync(file, "utf8");
const anchor = '  try { execSync("pkill -9 -f sing-box || pkill -9 -f xray || pkill -9 -f cloudflared", { stdio: "ignore" }); } catch (e) {}';
const replacement = '  try { execSync("pkill -9 -f \'[.]tmp/singbox\'; pkill -9 -f \'[.]tmp/web\'; pkill -9 -f \'[.]tmp/bot\'", { stdio: "ignore" }); } catch (e) {}';
const i = src.indexOf(anchor);
if (i === -1) {
  console.error("[错误] pkill 补丁锚点未找到，上游 index.js 可能已改版，安装中止（绝不带着会误杀同机节点的原样 pkill 继续装）");
  process.exit(1);
}
if (src.indexOf(anchor, i + anchor.length) !== -1) {
  console.error("[错误] pkill 补丁锚点出现多次，安装中止");
  process.exit(1);
}
src = src.slice(0, i) + replacement + src.slice(i + anchor.length);
fs.writeFileSync(file, src, "utf8");
console.log("[信息] pkill 补丁命中：只杀自家 .tmp 子进程（.tmp/singbox、.tmp/web、.tmp/bot），不误杀同机别的节点");
PKILL_PATCH_EOF
node --check "$INSTALL_DIR/index.js" || { echo "[错误] pkill 补丁后 index.js 语法校验失败" >&2; exit 1; }
# 出口 IP 补丁（V2.3.2）：EGRESS_IP=4|6 自己选，默认 IPv4。双栈机器不指定时系统优先 IPv6，
# 用户查 IP 会看到 IPv6 出口；按选择给 Xray/sing-box 出站加 domainStrategy。
node - "$INSTALL_DIR/index.js" "$EGRESS_IP" <<'EGRESS_PATCH_EOF'
"use strict";
const fs = require("fs");
const file = process.argv[2];
const egress = process.argv[3];
let src = fs.readFileSync(file, "utf8");
const xrayStrategy = egress === "6" ? "UseIPv6" : "UseIPv4";
const singStrategy = egress === "6" ? "ipv6_only" : "ipv4_only";
function replaceOnce(anchor, replacement, name) {
  const i = src.indexOf(anchor);
  if (i === -1) { console.error("[错误] 出口补丁锚点未找到: " + name + "，安装中止"); process.exit(1); }
  if (src.indexOf(anchor, i + anchor.length) !== -1) { console.error("[错误] 出口补丁锚点出现多次: " + name + "，安装中止"); process.exit(1); }
  src = src.slice(0, i) + replacement + src.slice(i + anchor.length);
}
replaceOnce(
  'outbounds: [{ protocol: "freedom", tag: "direct" }]',
  'outbounds: [{ protocol: "freedom", tag: "direct", settings: { domainStrategy: "' + xrayStrategy + '" } }]',
  "xray-outbound"
);
replaceOnce(
  'outbounds: [{ type: "direct", tag: "direct", udp_fragment: true }]',
  'outbounds: [{ type: "direct", tag: "direct", udp_fragment: true, domain_strategy: "' + singStrategy + '" }]',
  "singbox-outbound"
);
const otherXray = egress === "6" ? "UseIPv4" : "UseIPv6";
const otherSing = egress === "6" ? "ipv4_only" : "ipv6_only";
if (!src.includes(xrayStrategy) || !src.includes(singStrategy) || src.includes(otherXray) || src.includes(otherSing)) {
  console.error("[错误] 出口补丁残留检查失败，安装中止"); process.exit(1);
}
fs.writeFileSync(file, src, "utf8");
console.log("[信息] 出口补丁命中：EGRESS_IP=" + egress + "（" + xrayStrategy + " / " + singStrategy + "）");
EGRESS_PATCH_EOF
node --check "$INSTALL_DIR/index.js" || { echo "[错误] 出口补丁后 index.js 语法校验失败" >&2; exit 1; }

# V1.8：先记下用户本次是否手动传了 UUID / TUIC_PASSWORD（填默认值之前），
# 供结尾清理种子派生凭据文件时区分——手动传入的不删，只处理未传值的种子派生份。
if [ -n "${UUID:-}" ]; then USER_UUID_PASSED=1; else USER_UUID_PASSED=0; fi
if [ -n "${TUIC_PASSWORD:-}" ]; then USER_TUIC_PASSWORD_PASSED=1; else USER_TUIC_PASSWORD_PASSED=0; fi
UUID="${UUID:-}"; TUIC_PASSWORD="${TUIC_PASSWORD:-}"; TROJAN_PASSWORD="${TROJAN_PASSWORD:-}"
[ -n "$UUID" ] || UUID="$(tr -d '\n' < /proc/sys/kernel/random/uuid)"
[ -n "$TUIC_PASSWORD" ] || TUIC_PASSWORD="$(openssl rand -hex 16)"
if [ "$XPROTO" = "trojan" ] && [ -z "$TROJAN_PASSWORD" ]; then TROJAN_PASSWORD="$(openssl rand -hex 16)"; fi
TUIC_PORT="${TUIC_PORT:-}"; DIRECT_PORT="${DIRECT_PORT:-}"; SERVER_IP="${SERVER_IP:-}"
if [ -n "${TUIC_PORT}${DIRECT_PORT}" ] && [ -z "$SERVER_IP" ]; then
  SERVER_IP="$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null || curl -fsS --max-time 5 https://ipv4.icanhazip.com 2>/dev/null | tr -d '[:space:]' || true)"
  case "$SERVER_IP" in ''|*[!0-9.]*) echo "[错误] 自动探测公网 IP 失败，请用 SERVER_IP=<公网 IPv4> 重新运行" >&2; exit 1;; esac
fi
umask 077
{
  printf 'ARGO_DOMAIN=%s\n' "$ARGO_DOMAIN"
  printf 'ARGO_AUTH=%s\n' "$ARGO_AUTH"
  printf 'ARGO_PORT=%s\n' "$ARGO_PORT"
  printf 'ARGO_PROTOCOL=%s\n' "$ARGO_PROTOCOL"
  printf 'ARGO_CONNECTIONS=%s\n' "$ARGO_CONNECTIONS"
  printf 'CFIP=%s\n' "$CFIP"
  printf 'CFPORT=%s\n' "$CFPORT"
  printf 'UUID=%s\n' "$UUID"
  printf 'TUIC_PASSWORD=%s\n' "$TUIC_PASSWORD"
  [ "$XPROTO" = "trojan" ] && printf 'TROJAN_PASSWORD=%s\n' "$TROJAN_PASSWORD"
  printf 'WATCHDOG=%s\n' "$WATCHDOG"
  printf 'WATCHDOG_FAIL_LIMIT=%s\n' "$WATCHDOG_FAIL_LIMIT"
  printf 'TARGET_OS=alpine\n'
  [ -n "$TUIC_PORT" ] && printf 'TUIC_PORT=%s\n' "$TUIC_PORT"
  [ -n "$DIRECT_PORT" ] && printf 'DIRECT_PORT=%s\n' "$DIRECT_PORT"
  [ -n "$SERVER_IP" ] && printf 'SERVER_IP=%s\n' "$SERVER_IP"
  printf 'EGRESS_IP=%s\n' "$EGRESS_IP"
  true
} > "$INSTALL_DIR/.env"
chmod 600 "$INSTALL_DIR/.env"
printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'cd "$(dirname "$0")"' 'set -a; . ./.env; set +a' 'exec bash start.sh' > "$INSTALL_DIR/run.sh"
check_shebang "$INSTALL_DIR/run.sh"
chmod +x "$INSTALL_DIR/run.sh" "$INSTALL_DIR/start.sh"
# 预下载 cloudflared 与 Xray：上游 index.js 的 Node 下载器没有超时，TCP 已建立但长期无数据会挂死
# （2026-12-11 真机多次重试 read ETIMEDOUT，Xray 下载也超时过一次，同机 curl 却很快）。
# 先用 curl 带重试下好（index.js 见 .tmp/bot、.tmp/web 已存在就跳过下载）；失败只警告、不中断
# 安装，留给 index.js 自己重试，但若长时间无日志要先查网络。
case "$(uname -m)" in x86_64) DL_ARCH="amd64"; XRAY_ASSET="Xray-linux-64.zip";; aarch64) DL_ARCH="arm64"; XRAY_ASSET="Xray-linux-arm64-v8a.zip";; *) DL_ARCH=""; XRAY_ASSET="";; esac
if [ -n "$DL_ARCH" ]; then
  mkdir -p "$INSTALL_DIR/.tmp"
  if curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 10 --max-time 300 "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-$DL_ARCH" -o "$INSTALL_DIR/.tmp/bot.dl"; then
    BOT_SIZE="$(wc -c < "$INSTALL_DIR/.tmp/bot.dl" 2>/dev/null | tr -d ' ')"
    case "$BOT_SIZE" in ''|*[!0-9]*) BOT_SIZE=0;; esac
    if [ "$BOT_SIZE" -gt 10485760 ] && mv -f "$INSTALL_DIR/.tmp/bot.dl" "$INSTALL_DIR/.tmp/bot" && chmod 775 "$INSTALL_DIR/.tmp/bot"; then
      echo "[信息] cloudflared 已预下载到 $INSTALL_DIR/.tmp/bot（$BOT_SIZE 字节）"
    else
      rm -f "$INSTALL_DIR/.tmp/bot.dl"
      echo "[警告] cloudflared 预下载文件异常（大小 ${BOT_SIZE} 字节，须大于 10MB；2026.12.0 实测 40420102 字节），已删除残留 .dl 文件。失败不影响安装，index.js 会自己重试，但若长时间无日志要先查网络"
    fi
  else
    rm -f "$INSTALL_DIR/.tmp/bot.dl"
    echo "[警告] cloudflared 预下载失败，已删除残留 .dl 文件。失败不影响安装，index.js 会自己重试，但若长时间无日志要先查网络"
  fi
  # Xray 版本与上游 index.js 内置 XRAY_VER 对齐（25.1.30），压缩包资产名按架构区分；
  # 下到 .tmp/web.dl，解压出 xray 再改名 .tmp/web（与上游自己的落点一致）。
  if curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 10 --max-time 300 "https://github.com/XTLS/Xray-core/releases/download/v25.1.30/$XRAY_ASSET" -o "$INSTALL_DIR/.tmp/web.dl" && [ -s "$INSTALL_DIR/.tmp/web.dl" ] && python3 -c 'import zipfile,sys; zipfile.ZipFile(sys.argv[1]).extract("xray", sys.argv[2])' "$INSTALL_DIR/.tmp/web.dl" "$INSTALL_DIR/.tmp" && [ -s "$INSTALL_DIR/.tmp/xray" ] && mv -f "$INSTALL_DIR/.tmp/xray" "$INSTALL_DIR/.tmp/web" && chmod 775 "$INSTALL_DIR/.tmp/web"; then
    rm -f "$INSTALL_DIR/.tmp/web.dl"
    echo "[信息] Xray 已预下载并解压到 $INSTALL_DIR/.tmp/web"
  else
    rm -f "$INSTALL_DIR/.tmp/web.dl" "$INSTALL_DIR/.tmp/xray"
    echo "[警告] Xray 预下载/解压失败，已删除残留 .dl 文件。失败不影响安装，index.js 会自己重试，但若长时间无日志要先查网络"
  fi
fi
INSTALL_START_TS="$(date +%s 2>/dev/null || echo 0)"
: > "$INSTALL_DIR/install.log" 2>/dev/null || true
if [ -e /run/openrc/softlevel ] && command -v rc-service >/dev/null 2>&1 && command -v rc-update >/dev/null 2>&1 && [ "${EISHARE_FORCE_NOHUP:-0}" != "1" ]; then
  SERVICE_MODE="openrc"
  cat > /etc/init.d/eishare-argo <<INIT_EOF
#!/sbin/openrc-run
description="eishare Argo XHTTP+TUIC (Xray + sing-box + cloudflared)"
command="/bin/bash"
command_args="$INSTALL_DIR/run.sh"
command_background="yes"
pidfile="/run/eishare-argo.pid"
directory="$INSTALL_DIR"
output_log="$INSTALL_DIR/install.log"
error_log="$INSTALL_DIR/install.log"
depend() {
    need net
    after firewall
}
INIT_EOF
  check_shebang /etc/init.d/eishare-argo
  chmod +x /etc/init.d/eishare-argo
  rc-update add eishare-argo default >/dev/null 2>&1 || true
  rc-service eishare-argo restart || rc-service eishare-argo start
  echo "[信息] OpenRC 服务已启动：eishare-argo（rc-service eishare-argo status 查看状态）"
else
  SERVICE_MODE="nohup"
  echo "[注意] 未检测到正在运行的 OpenRC（多为容器环境），改用 nohup 后台启动：重启后需手动拉起（cd $INSTALL_DIR && nohup bash run.sh > install.log 2>&1 &）"
  if [ -f "$INSTALL_DIR/nohup.pid" ]; then OLD_PID="$(cat "$INSTALL_DIR/nohup.pid" 2>/dev/null || echo '')"; case "$OLD_PID" in ''|*[!0-9]*) ;; *) kill "$OLD_PID" 2>/dev/null || true; sleep 2;; esac; fi
  cd "$INSTALL_DIR" && nohup bash run.sh >"$INSTALL_DIR/install.log" 2>&1 &
  printf '%s' "$!" > "$INSTALL_DIR/nohup.pid"
fi
if [ "$WATCHDOG" = "1" ]; then
  # dcron 包只在缺 crontab 时才装：包内提供 /usr/bin/crontab 与名为 crond 的守护进程，无 dcron 服务（与 install-alpine.sh 最新版一致）
  if ! command -v crontab >/dev/null 2>&1; then
    apk add --no-cache dcron >/dev/null 2>&1 || echo "[注意] dcron 安装失败，外层看门狗可能无法运行"
  fi
  cat > "$INSTALL_DIR/watchdog.sh" <<'WDEOS'
#!/usr/bin/env bash
# 外层看门狗（Alpine 版）：仿 singbox-lite 的 cron keepalive，并补上 TCP 探活
DIR="$(cd "$(dirname "$0")" && pwd)"
exec 9>/run/eishare-argo-watchdog.lock
if command -v flock >/dev/null 2>&1; then flock -n 9 || exit 0; fi
[ -f "$DIR/.env" ] || exit 0
set -a; . "$DIR/.env"; set +a
LOG="$DIR/watchdog.log"; STATE="$DIR/.watchdog-fails"
FAIL_LIMIT="${WATCHDOG_FAIL_LIMIT:-2}"; PORT="${ARGO_PORT:-8001}"
log() { printf '%s %s\n' "$(date '+%F %T')" "$1" >> "$LOG"; }
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG" 2>/dev/null | tr -d ' ')" -gt 1048576 ]; then tail -n 1000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"; fi
service_alive() {
  if [ -e /run/openrc/softlevel ] && [ -x /etc/init.d/eishare-argo ]; then
    rc-service eishare-argo status >/dev/null 2>&1
  elif [ -f "$DIR/nohup.pid" ]; then
    P="$(cat "$DIR/nohup.pid" 2>/dev/null || echo '')"
    case "$P" in ''|*[!0-9]*) return 1;; esac
    kill -0 "$P" 2>/dev/null
  else
    return 1
  fi
}
has_openrc() {
  [ -e /run/openrc/softlevel ] && [ -x /etc/init.d/eishare-argo ]
}
service_restart() {
  if has_openrc; then
    rc-service eishare-argo restart
  else
    if [ ! -f "$DIR/run.sh" ]; then return 1; fi
    if [ -f "$DIR/nohup.pid" ]; then
      P="$(cat "$DIR/nohup.pid" 2>/dev/null || echo '')"
      case "$P" in ''|*[!0-9]*) ;; *) kill "$P" 2>/dev/null || true;; esac
      sleep 2
    fi
    cd "$DIR" && nohup bash run.sh >>"$DIR/install.log" 2>&1 &
    printf '%s' "$!" > "$DIR/nohup.pid"
  fi
}
if ! service_alive; then
  if has_openrc; then
    log "服务未运行，正在通过 OpenRC 重启 eishare-argo"
    service_restart || log "OpenRC 重启失败，请手动拉起：rc-service eishare-argo restart"
  elif service_restart; then
    log "服务未运行，无 OpenRC，已用 nohup 方式重新拉起 eishare-argo"
  else
    log "已达重启阈值但无 OpenRC、无法重启，请手动拉起（cd $DIR && nohup bash run.sh >>install.log 2>&1 &）"
  fi
  printf '0\n' > "$STATE"; exit 0
fi
if (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; then
  PREV_FAILS="$(cat "$STATE" 2>/dev/null || echo 0)"
  case "$PREV_FAILS" in ''|*[!0-9]*) PREV_FAILS=0;; esac
  if [ "$PREV_FAILS" -ne 0 ]; then log "TCP 探活 127.0.0.1:$PORT 恢复（此前连续失败 $PREV_FAILS 次），失败计数清零"; fi
  printf '0\n' > "$STATE"; exit 0
fi
FAILS="$(cat "$STATE" 2>/dev/null || echo 0)"
case "$FAILS" in ''|*[!0-9]*) FAILS=0;; esac
FAILS=$((FAILS + 1))
log "TCP 探活 127.0.0.1:$PORT 失败（连续 $FAILS/$FAIL_LIMIT 次）"
if [ "$FAILS" -ge "$FAIL_LIMIT" ]; then
  if has_openrc; then
    log "达到阈值，正在通过 OpenRC 重启 eishare-argo（固定隧道复用同一 Token，域名不变）"
    service_restart || log "OpenRC 重启失败，请手动拉起：rc-service eishare-argo restart"
  elif service_restart; then
    log "达到阈值，无 OpenRC，已用 nohup 方式重启 eishare-argo（固定隧道复用同一 Token，域名不变）"
  else
    log "已达重启阈值但无 OpenRC、无法重启，请手动拉起（cd $DIR && nohup bash run.sh >>install.log 2>&1 &）"
  fi
  printf '0\n' > "$STATE"
else
  printf '%s\n' "$FAILS" > "$STATE"
fi
WDEOS
  check_shebang "$INSTALL_DIR/watchdog.sh"
  chmod +x "$INSTALL_DIR/watchdog.sh"
  CRON_TMP="$(mktemp)"
  { crontab -l 2>/dev/null | grep -v 'eishare-argo-watchdog' || true; printf '* * * * * /bin/bash %s/watchdog.sh # eishare-argo-watchdog\n' "$INSTALL_DIR"; } > "$CRON_TMP"
  crontab "$CRON_TMP" && rm -f "$CRON_TMP"
  crond_running() { pidof crond >/dev/null 2>&1 || pgrep crond >/dev/null 2>&1; }
  # cron 服务探测：dcron 4.6-r0 包内只有 /usr/bin/crontab 与 /usr/sbin/crond，
  # 没有 /etc/init.d/dcron，也没有 /usr/sbin/dcron，守护进程二进制就叫 crond；
  # 常规 Alpine 镜像上 cron 服务只能是 busybox-openrc 的 crond。下面的 dcron 分支
  # 只为手工写过 /etc/init.d/dcron 服务文件的机器保留。2026-12-11 真机教训：写死
  # dcron 会 rc-update 失败、整次安装被回滚——必须按 /etc/init.d 实查探测。
  # crond_running() 查 crond 进程名可同时覆盖 busybox crond 与 dcron 守护进程，
  # 不会漏检、不会双开（同 install-alpine.sh）。
  CRON_SVC=""
  if [ -x /etc/init.d/dcron ]; then CRON_SVC="dcron"; elif [ -x /etc/init.d/crond ]; then CRON_SVC="crond"; fi
  if [ -e /run/openrc/softlevel ] && command -v rc-service >/dev/null 2>&1 && [ -n "$CRON_SVC" ]; then
    rc-update add "$CRON_SVC" default >/dev/null 2>&1 || true
    rc-service "$CRON_SVC" restart >/dev/null 2>&1 || rc-service "$CRON_SVC" start >/dev/null 2>&1 || true
  fi
  if ! crond_running; then
    crond 2>/dev/null || /usr/sbin/crond 2>/dev/null || busybox crond 2>/dev/null || true
    sleep 1
  fi
  if crond_running; then
    echo "[信息] 外层看门狗已启用：${CRON_SVC:-cron} 每分钟探活（已实查 crond 正在运行），连续 $WATCHDOG_FAIL_LIMIT 次失败自动重启，日志 $INSTALL_DIR/watchdog.log"
  else
    echo "[警告] cron 任务已写入，但未检测到 crond 进程，外层看门狗暂时不会运行。请手动启动：rc-service ${CRON_SVC:-crond} start（OpenRC）或直接运行 crond，并确认开机自启。"
  fi
fi
echo "[信息] 等待节点生成订阅（最长 90 秒）…"
B64=""; WAITED=0
while [ "$WAITED" -lt 90 ]; do
  B64="$(grep -E '^[A-Za-z0-9+/]{100,}={0,2}$' "$INSTALL_DIR/sub.txt" 2>/dev/null | head -n 1 || true)"
  [ -n "$B64" ] && break
  sleep 5; WAITED=$((WAITED + 5))
done
[ -n "$B64" ] || { echo "[错误] 90 秒内未生成订阅，请查日志：rc-service eishare-argo status 或 tail $INSTALL_DIR/install.log" >&2; exit 1; }
echo "==================== Base64 订阅（sub.txt 中间那行） ===================="
printf '%s\n' "$B64"
echo "==================== 解码后的节点链接 ===================="
LINKS="$(printf '%s' "$B64" | base64 -d 2>/dev/null | tr -d '\r' || true)"
printf '%s\n' "$LINKS"
echo "=================================================================="
# 明文链接另写一份 links.txt（600）：以后直接 cat 它就能粘贴，不要整段 cat sub.txt
# （sub.txt 上下是横幅、只有中间一行是 Base64，整段粘贴到客户端用不了）。
# 写之前先校验：2 条 XHTTP 线（按所选协议）+ TUIC 直连开启时再加 1 条 tuic://。
# 上游 DIRECT_PORT = DIRECT_PORT || SERVER_PORT || TUIC_PORT，任一非空就部署 TUIC
# 直连并生成 tuic:// 链接，所以只开 DIRECT_PORT 不开 TUIC_PORT 期望也是 3 条，
# 不是 2 条；两个都没开才是 2 条。下面的 TUIC_UDP_PORT 取法与上游一致，勿改。
# 条数/格式不对就大声警告且不写文件，避免留一个坏 links.txt 误导人。
# 计数必须按解码后的链接数（下面 LINK_TOTAL 数的是解码出的 LINKS），不要按
# wc -l sub.txt：sub.txt 共 3 行但第 3 行尾横幅无换行，wc -l 只显示 2，
# 那不代表文件坏了，更不能拿它当链接条数。
TUIC_UDP_PORT="${DIRECT_PORT:-}"
if [ -z "$TUIC_UDP_PORT" ]; then TUIC_UDP_PORT="${TUIC_PORT:-}"; fi
EXPECTED_LINKS=1; EXPECTED_TUIC=0
if [ -n "$TUIC_UDP_PORT" ]; then EXPECTED_LINKS=2; EXPECTED_TUIC=1; fi
LINK_TOTAL="$(printf '%s\n' "$LINKS" | grep -c . || true)"
X_LINK_COUNT="$(printf '%s\n' "$LINKS" | grep -c "^${XPROTO}://" || true)"
TUIC_LINK_COUNT="$(printf '%s\n' "$LINKS" | grep -c '^tuic://' || true)"
LINK_OK=0
if [ "$LINK_TOTAL" = "$EXPECTED_LINKS" ] && [ "$X_LINK_COUNT" = "1" ] && [ "$TUIC_LINK_COUNT" = "$EXPECTED_TUIC" ]; then LINK_OK=1; fi
rm -f "$INSTALL_DIR/links.txt"
if [ "$LINK_OK" = "1" ]; then
  printf '%s\n' "$LINKS" > "$INSTALL_DIR/links.txt"
  chmod 600 "$INSTALL_DIR/links.txt"
  echo "[信息] 明文链接已写入 $INSTALL_DIR/links.txt（权限 600，共 $LINK_TOTAL 条，按解码后的链接数计，不按 wc -l sub.txt）。以后想再取链接，直接 cat $INSTALL_DIR/links.txt 就能粘贴，不要 cat sub.txt（整段含横幅，粘贴到客户端用不了；直接 wc -l sub.txt 会显示 2，不代表文件坏了）"
else
  echo "[警告] 解码出的链接校验未通过（共 $LINK_TOTAL 条，期望 $EXPECTED_LINKS 条：1 条 ${XPROTO}://（h3） + $EXPECTED_TUIC 条 tuic://），已拒绝写入 links.txt，避免留一个坏文件。请用页面上的取链接命令手动核对 sub.txt 中间一行，并查服务日志（$INSTALL_DIR/install.log，Debian systemd 另看 journalctl -u eishare-argo）" >&2
fi
# V1.8：服务已起来、订阅已生成，此时处理不开 TUIC 的种子派生凭据文件
# （Trojan 删 uuid.txt + tuic_password.txt；VLESS 只删 tuic_password.txt）。
cleanup_seed_credentials
echo "==================== 安装后自检 ===================="
echo "订阅能生成不代表隧道通了，以 cloudflared 日志与客户端 h3 → TUIC 实测为准。"
echo "[信息] 首次启动出现一次 socket hang up 后重试成功是已知 transient 现象，不是安装失败；下面等 Xray 回源端口真正监听、且 cloudflared 连上边缘节点（必过项）再判成功。"
XRAY_OK=0
if wait_xray_listening; then XRAY_OK=1; fi
echo "[信息] 等待 cloudflared 连上边缘节点（最长 ${EDGE_WAIT_LIMIT} 秒，必过项）…Token 错了或过期时 cloudflared 会 3 秒一次无限重连刷日志，这是 Token 问题不是网络问题，不要等它自己恢复。"
EDGE_OK=0; EDGE_WAITED=0
while [ "$EDGE_WAITED" -lt "$EDGE_WAIT_LIMIT" ]; do
  if edge_connected; then EDGE_OK=1; break; fi
  sleep 3; EDGE_WAITED=$((EDGE_WAITED + 3))
done
if [ "$EDGE_OK" != "1" ] && edge_connected; then EDGE_OK=1; fi
SELF_FAIL=0
if service_alive_check; then
  echo "✓ 服务在跑（$SERVICE_MODE）"
else
  echo "✗ 服务未运行 → 查服务状态（systemctl status eishare-argo / rc-service eishare-argo status）与日志 $INSTALL_DIR/install.log（Debian systemd 另看 journalctl -u eishare-argo）"
  SELF_FAIL=$((SELF_FAIL + 1))
fi
if [ "$XRAY_OK" = "1" ] || tcp_listening "$ARGO_PORT"; then
  XRAY_OK=1
  echo "✓ Xray 在监听回源端口 127.0.0.1:$ARGO_PORT（首次启动出现一次 socket hang up 后重试成功是已知 transient 现象，不是安装失败）"
else
  echo "✗ Xray 连续重试后仍未监听回源端口 127.0.0.1:$ARGO_PORT → 查 $INSTALL_DIR/install.log（Debian systemd 另看 journalctl -u eishare-argo），确认 $INSTALL_DIR/.tmp/web 已下载、$ARGO_PORT 未被别的进程占用（首次 socket hang up 本身不是失败，等满仍不监听才算真失败）"
  SELF_FAIL=$((SELF_FAIL + 1))
fi
if [ -z "$TUIC_UDP_PORT" ]; then
  echo "— TUIC 未启用（未填 TUIC/DIRECT 端口），跳过 UDP 监听检查"
elif udp_listening "$TUIC_UDP_PORT"; then
  echo "✓ TUIC UDP 端口 $TUIC_UDP_PORT 在监听"
elif [ "$UDP_CHECK_TOOL" = "none" ]; then
  echo "? TUIC UDP 端口 $TUIC_UDP_PORT 未能检测（本机无 ss/netstat）→ 查 $INSTALL_DIR/install.log 里 sing-box 的监听日志，并从客户端实测 TUIC"
else
  echo "✗ TUIC UDP 端口 $TUIC_UDP_PORT 未监听 → 查 $INSTALL_DIR/install.log 里 sing-box 报错，并确认防火墙/安全组放行 UDP $TUIC_UDP_PORT（NAT 容器还要在面板做 UDP 端口映射）"
  SELF_FAIL=$((SELF_FAIL + 1))
fi
if [ "$EDGE_OK" = "1" ]; then
  echo "✓ cloudflared 日志已出现「已连接边缘节点」（必过项）"
else
  echo "✗ [错误] 等了 ${EDGE_WAIT_LIMIT} 秒 cloudflared 日志仍未出现「已连接边缘节点」，必过项未通过，安装判定失败 → 请检查 ARGO_AUTH 是否正确/过期，去 Cloudflare 后台轮换 Token 后重装，不要等它自己恢复。Token 错了或过期时 cloudflared 会 3 秒一次无限重连刷日志，这是 Token 问题不是网络问题；同时核对域名回源端口，并查 $INSTALL_DIR/install.log（Debian systemd 另看 journalctl -u eishare-argo）里 cloudflared 报错" >&2
  SELF_FAIL=$((SELF_FAIL + 1))
fi
if [ "$WATCHDOG" != "1" ]; then
  echo "— 外层 cron 看门狗已关闭，跳过 cron 条目检查"
elif crontab -l 2>/dev/null | grep -q 'eishare-argo-watchdog' && crond_running; then
  echo "✓ cron 里有看门狗条目"
else
  echo "✗ cron 看门狗未就绪（条目缺失或 crond 未运行）→ 运行 crontab -l 核对，查 $INSTALL_DIR/watchdog.log，并启动 crond（rc-service crond start 或直接运行 crond）"
  SELF_FAIL=$((SELF_FAIL + 1))
fi
if [ "$LINK_OK" = "1" ]; then
  echo "✓ 按解码后的链接数校验通过：共 $LINK_TOTAL 条链接，已写入 $INSTALL_DIR/links.txt（计数不按 wc -l sub.txt，尾横幅无换行时 wc -l 显示 2 是正常的）"
else
  echo "✗ 解码链接校验未通过（按解码后的链接数计 $LINK_TOTAL/$EXPECTED_LINKS 条，不按 wc -l sub.txt）→ 用页面上的取链接命令手动核对 sub.txt 中间一行，并查 $INSTALL_DIR/install.log"
  SELF_FAIL=$((SELF_FAIL + 1))
fi
if [ "$SELF_FAIL" = "0" ]; then
  echo "自检全部通过。最后从客户端按 h3 → TUIC 逐个实测一遍才算通。"
else
  echo "[警告] 自检有 $SELF_FAIL 项未通过，按上面 ✗ 后面的下一步逐项排查；不要只看订阅已生成就当装好了。" >&2
fi
if [ "$LINK_OK" = "1" ]; then
  echo "以后想再取链接，直接 cat $INSTALL_DIR/links.txt 就能粘贴，不要 cat sub.txt。"
else
  echo "links.txt 未生成（见上面警告），修好后重跑安装命令，或用页面上的取链接命令手动解码 sub.txt。"
fi
if [ -n "${CRED_CLEANUP_MSG:-}" ]; then
  echo "[信息] 凭据文件清理结果：$CRED_CLEANUP_MSG。"
fi
# V1.8 必过项收口：Xray 连续重试仍不监听、或 cloudflared 超时未连上边缘，
# 都大声报错并以非零退出，不要让安装看起来像成功了。
INSTALL_FAILED=0
if [ "${XRAY_OK:-0}" != "1" ]; then
  echo "[错误] Xray 连续重试后仍未监听回源端口 127.0.0.1:$ARGO_PORT，安装判定失败并退出（首次 socket hang up 后重试成功不算失败，等满仍不监听才算）。请查日志后重装。" >&2
  INSTALL_FAILED=1
fi
if [ "${EDGE_OK:-0}" != "1" ]; then
  echo "[错误] cloudflared 未连上边缘节点（日志里没有「已连接边缘节点」），安装判定失败并退出：请检查 ARGO_AUTH 是否正确/过期，去 Cloudflare 后台轮换 Token 后重装，不要等它自己恢复。" >&2
  INSTALL_FAILED=1
fi
if [ "$INSTALL_FAILED" = "1" ]; then exit 1; fi
echo "安装流程结束。测试顺序：先 h3，最后 TUIC。改变量请改 $INSTALL_DIR/.env 后重启服务（rc-service eishare-argo restart）。"
