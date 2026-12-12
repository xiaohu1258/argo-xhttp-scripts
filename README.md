# argo-xhttp-scripts

Argo XHTTP 命令生成器（V2.3.2）的安装脚本托管仓库。脚本本身**不含任何域名、Token、UUID 或口令**，全部参数从环境变量读取，缺必填变量会点名报错退出。参数由生成器页面调好后拼成几行 `export`，服务器粘贴短命令即可自行下载脚本安装。

命令生成器：https://muse.ai/s/argo-xhttp-ming-ling-sheng-cheng-qi-xmr6xnfxixlixdxaa/NtW4aXFBZuAKTuXqhEzzoD6YH-1sNbR9zLLMJfiLL4s

## 脚本

| 文件 | 系统 | 运行方式 |
| --- | --- | --- |
| `install-alpine.sh` | Alpine 3.19+（root，amd64/arm64） | `sh install-alpine.sh`（开头是 POSIX sh 引导，会先 `apk add --no-cache bash` 再用 Bash 跑安装主体） |
| `install.sh` | Debian / Ubuntu（root，amd64/arm64） | `bash install.sh` |

默认协议为 Trojan-XHTTP，只生成 h3 链接（h2 已全局移除）；VLESS 靠环境变量 `XPROTO=vless` 在同一份脚本里切换，同样只生成 h3 链接，不需要两份变体。

## 短命令示例（占位符，勿直接照抄）

Alpine + Trojan 示例（Debian 把脚本名换成 `install.sh`、运行换成 `bash`，`TARGET_OS=debian`）：

```sh
export TARGET_OS='alpine' XPROTO='trojan' ARGO_DOMAIN='<你的固定隧道域名>' ARGO_AUTH='<你的隧道 Token>'
export ARGO_PORT='8443' ARGO_PROTOCOL='quic' ARGO_CONNECTIONS='1' CFIP='www.teamviewer.com' CFPORT='443'
export UUID='<UUID，留空安装时真随机生成>' TUIC_PASSWORD='<TUIC 密码，留空真随机>' TROJAN_PASSWORD='<Trojan 口令，留空真随机>'
export TUIC_PORT='58796' DIRECT_PORT='' SERVER_IP='' WATCHDOG='1' WATCHDOG_FAIL_LIMIT='2' INSTALL_DIR='/opt/eishare-argo-xhttp-tuic'
curl -fsSL https://raw.githubusercontent.com/xiaohu1258/argo-xhttp-scripts/main/install-alpine.sh -o /tmp/install-alpine.sh && [ "$(wc -c < /tmp/install-alpine.sh 2>/dev/null || echo 0)" -gt 10000 ] && head -n 1 /tmp/install-alpine.sh | grep -q '^#!' && sh /tmp/install-alpine.sh || echo "[错误] 脚本下载失败或校验不过，未执行或安装未完成" >&2
```

机器没有 curl 时，把最后一行开头换成 `wget -qO /tmp/install-alpine.sh https://raw.githubusercontent.com/xiaohu1258/argo-xhttp-scripts/main/install-alpine.sh`，其余不变。

注意：短命令的 export 行里含 Token，不要发聊天、不要截图外传；粘贴后会进 shell 历史，装完记得清掉那条历史。

## 环境变量

| 变量 | 必填 | 默认 | 说明 |
| --- | --- | --- | --- |
| `ARGO_DOMAIN` | 是 | — | Cloudflare 固定隧道域名，如 `tunnel.example.com` |
| `ARGO_AUTH` | 是 | — | Cloudflare 固定隧道 Token（长度须 > 30） |
| `TARGET_OS` | 否 | 与脚本对应 | `alpine` / `debian`，与所跑脚本不一致会报错退出 |
| `XPROTO` | 否 | `trojan` | XHTTP 线协议：`trojan`（默认）/ `vless`，只生成 h3 链接 |
| `ARGO_PORT` | 否 | `8001` | Xray 本地回源端口，须与隧道回源地址一致 |
| `ARGO_PROTOCOL` | 否 | `quic` | cloudflared 隧道协议：`quic` / `http2` |
| `ARGO_CONNECTIONS` | 否 | `1` | 隧道连接数 |
| `CFIP` | 否 | `www.teamviewer.com` | CDN 优选 IP / 域名 |
| `CFPORT` | 否 | `443` | 优选端口 |
| `UUID` | 否 | 留空真随机生成 | VLESS 用；Trojan 线时供 TUIC 用 |
| `TUIC_PASSWORD` | 否 | 留空真随机生成 | TUIC 密码 |
| `TROJAN_PASSWORD` | 否 | 留空真随机生成 | Trojan 口令（`XPROTO=trojan` 时用，只用字母、数字、`._~-`） |
| `EGRESS_IP` | 否 | `4` | 出口 IP：`4`=IPv4 出口，`6`=IPv6 出口（双栈机器不指定时系统优先 IPv6） |
| `TUIC_PORT` | 否 | 空（自动分配） | TUIC 固定 UDP 端口；NAT 容器还需在面板做 UDP 端口映射 |
| `DIRECT_PORT` | 否 | 空（不启用） | 直连端口（上游取它优先于 `TUIC_PORT`） |
| `SERVER_IP` | 否 | 空（自动探测） | 服务器公网 IPv4，TUIC / 直连用 |
| `WATCHDOG` | 否 | `1` | 外层 cron 看门狗开关（Debian 非 systemd 环境不装） |
| `WATCHDOG_FAIL_LIMIT` | 否 | `2` | 探活连续失败几次才重启 |
| `INSTALL_DIR` | 否 | `/opt/eishare-argo-xhttp-tuic` | 安装目录（绝对路径） |

## 说明

- 一个域名在 Cloudflare 后台只能指一个回源端口；域名已被别的节点占用时要另加域名或改回源端口。
- 装完明文链接写在安装目录的 `links.txt`（权限 600）；`sub.txt` 只有中间一行是 Base64，不要整段复制。
- 订阅能生成不代表隧道通了，以 cloudflared 日志出现「已连接边缘节点」与客户端 h3 → TUIC 实测为准。
