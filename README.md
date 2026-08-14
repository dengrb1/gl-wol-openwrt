# GL-WOL OpenWrt

GL-WOL 是一个面向 OpenWrt 的低内存 Wake-on-LAN 控制面板。它把一个
经过认证的 HTTPS CGI 页面和一个很小的 C UDP 发包器打成 `.ipk`，适合
GL-BE6500 这类 aarch64 路由器，也尽量照顾 OpenWrt 19.07 及更新版本。

项目默认只监听 `127.0.0.1`，不会因为安装插件就打开 LAN/WAN 端口。推荐
通过 ZeroTier 访问；Tailscale 可以作为第二私网入口；Cloudflare Tunnel
保留为最后的应急通道，默认不安装、不启动，也不会把令牌放进仓库。

## 特性与资源占用

- 仅一个低并发 `uhttpd` 实例，单 worker、无 Node/Python/容器常驻进程。
- 唤醒器是一次性执行的 C 程序，使用普通 UDP 广播，不需要 root 或 raw
  socket；发送结束立即退出。
- 默认不启动 `cloudflared`、Tailscale 或其他公网隧道。ZeroTier/Tailscale
  的内存开销由它们各自的 OpenWrt 服务决定，GL-WOL 本身不重复启动它们。
- CSRF、严格 MAC 校验、Secure/HttpOnly/SameSite cookie、请求体上限、安全
  响应头、唤醒请求限速，以及修改密码时撤销全部会话。
- 不依赖 LuCI；只有 `uhttpd`、OpenSSL 工具和 OpenWrt 基础 BusyBox 命令。

## 安装

### 使用 OpenWrt SDK 构建

把本目录放进 SDK 的 `package/`（例如 `package/gl-wol`），然后执行：

```sh
make package/gl-wol/compile V=s
```

产物位于 SDK 的 `bin/` 目录。不要把 `.ipk`、SDK 输出或目标二进制提交到
Git；它们已在 `.gitignore` 中排除。

### 生成 GL-BE6500 Release 包

面向 `OpenWrt 23.05-SNAPSHOT / ipq53xx/generic / aarch64_cortex-a53_neon-vfpv4`
的 Release 包使用静态 musl 发包器，构建机需要 Zig 及 Python：

```powershell
./scripts/build-release.ps1 -ZigPath zig
```

它会生成 `dist/gl-wol_1.0.0-1_aarch64_cortex-a53_neon-vfpv4.ipk` 及对应
`.sha256` 文件。其他 OpenWrt 版本和架构应使用对应 SDK 构建，不应安装这个
目标专用 Release 包。

### 在路由器上安装

```sh
opkg update
opkg install gl-wol_1.0.0-1_*.ipk
```

安装脚本会创建 `wol` 服务账户、生成自签名证书和一次性应用密码。通过
SSH 在路由器上读取一次密码：

```sh
gl-wolctl show-initial-password
```

登录后立即在页面底部修改密码；也可以在 SSH 中安全地交互式修改：

```sh
gl-wolctl set-password
```

初始监听地址是回环地址，因此下一步必须把它改成路由器的私网地址。

## 推荐入口：ZeroTier

1. 在 ZeroTier Central 授权路由器成员，并让手机/电脑加入同一个网络。
2. 在路由器上查询 ZeroTier IPv4 地址（通常来自 `zt*` 接口）。
3. 只把该地址写入监听配置并重启：

   ```sh
   uci set gl-wol.main.listen_addr='10.x.x.x'
   uci commit gl-wol
   /etc/init.d/gl-wol restart
   ```

4. 客户端打开 `https://10.x.x.x:18443/cgi-bin/wol`。首次使用自签名证书
   会有浏览器提示；应通过 SSH 或证书指纹核对后再信任。

ZeroTier 网络本身提供端到端加密；GL-WOL 仍保留 HTTPS，避免密码在本地
诊断、代理或误配置环境中以明文出现。不要把 `listen_addr` 改成
`0.0.0.0`，也不要在 WAN 上做端口转发。

## Tailscale 入口（可选）

让路由器和客户端登录同一个 Tailnet，使用 `tailscale ip -4` 查到路由器的
`100.x.x.x` 地址，然后按上面的 UCI 步骤写入 `listen_addr`。访问 URL 仍是：

```text
https://100.x.x.x:18443/cgi-bin/wol
```

Tailscale 在这类路由器上通常比 ZeroTier 占用更多内存；请只启用你需要的
一个私网入口。

## Cloudflare Tunnel 应急通道

Cloudflare 仅用于 ZeroTier/Tailscale 不可用时的临时访问。它的进程内存
明显高于 GL-WOL，因此不会随包自动安装或启动。

1. 安装与你的 OpenWrt 架构匹配的 `cloudflared`，并独立核对官方 SHA-256。
2. 复制示例并填入 Cloudflare Dashboard 生成的 Tunnel Token：

   ```sh
   mkdir -p /etc/gl-wol-cloudflare
   cp /usr/share/gl-wol/cloudflare-token.env.example /etc/gl-wol-cloudflare/token.env
   vi /etc/gl-wol-cloudflare/token.env
   addgroup -S cf-tunnel 2>/dev/null || true
   chown root:cf-tunnel /etc/gl-wol-cloudflare /etc/gl-wol-cloudflare/token.env
   chmod 710 /etc/gl-wol-cloudflare
   chmod 640 /etc/gl-wol-cloudflare/token.env
   /etc/init.d/gl-wol-cloudflared enable
   /etc/init.d/gl-wol-cloudflared start
   ```

3. 在 Cloudflare Tunnel 的 public hostname 中将 origin 指向
   `https://127.0.0.1:18443`，仅对这个自签名本地 origin 启用 **No TLS
   Verify**。Cloudflare 到浏览器的公网连接仍应保持 HTTPS。

Token 只应存在于路由器的 root-owned 文件中；不要把它粘贴到 issue、日志、
截图或 Git。停用应急通道：

```sh
/etc/init.d/gl-wol-cloudflared disable
/etc/init.d/gl-wol-cloudflared stop
```

若 Cloudflare hostname 面向 Internet，请再使用 Cloudflare Access 或等效的
身份验证策略。应用密码是第二道防线，但不应单独承担公网入口的访问控制。

## 目录与兼容性

| 路径 | 作用 |
| --- | --- |
| `/etc/config/gl-wol` | 监听地址和端口（UCI） |
| `/etc/gl-wol/auth.conf` | `wol` 用户可读的 SHA-512-crypt 哈希 |
| `/etc/gl-wol/clients.conf` | 设备名、MAC、LAN 接口 |
| `/var/run/gl-wol/` | tmpfs 会话、限速和审计状态 |
| `/usr/libexec/gl-wol/wol-send` | 一次性 UDP 魔术包发送器 |

包不覆盖已有 `clients.conf`，升级时保留用户配置。卸载会停止服务并移除
包管理的文件；如需彻底删除密码、证书和设备列表，请在确认备份后手动
删除 `/etc/gl-wol`。

## 本地验证

在 Windows 开发机上可先运行：

```text
make -C tests check
```

这会检查必需文件、脚本换行和危险 `eval`，并在本机有 POSIX C 头时编译
C 源码；原生 Windows MinGW 会明确跳过 C 编译，必须再在 OpenWrt SDK 中
验证。最终 `.ipk` 仍应在对应 SDK 中构建，并在目标路由器上验证私网访问和
实际唤醒。目标电脑还必须在 BIOS、
网卡驱动和操作系统中开启 Wake-on-LAN，且网卡保持待机供电。

## 项目简介

GL-WOL 的目标是“只在需要时发一个包”：没有数据库、前端依赖、遥测或
第三方 CDN。它不是远程桌面，也不会修改路由器管理、SSH 或防火墙规则；
它只允许已登录用户向 LAN 的 `br-lan` 发送经过校验的魔术包。

## License

MIT，见 [LICENSE](LICENSE)。
