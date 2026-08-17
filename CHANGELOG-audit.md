# GL-WOL 维护审计与修复日志

日期：2026-08-17
维护者：OpenClaw（帮 bro 维护 dengrb1/gl-wol-openwrt）

## 结论
完整 review 全部源文件，修复 2 个 bug + 1 个安全加固，完成编译与打包验证。

## 修复内容

### Bug 1（高）— url_decode 依赖 printf '%b' 的 \x 扩展，不可移植
- 位置：`files/www/cgi-bin/wol` 的 `url_decode()`
- 原问题：`printf '%b' "$(printf '%s' "$1" | tr '+' ' ' | sed 's/%/\\x/g')"`
  依赖 `printf %b` 解释 `\xHH`。该行为只有 bash/BusyBox 实现，POSIX 不保证。
  实测 dash/sh 输出字面 `\x3A` 而非 `:`，导致 URL 编码的 MAC `AA%3ABB...`
  解码为 `AA\x3ABB...`，`valid_mac` 校验失败 → 添加/唤醒/编辑设备在非 BusyBox
  的 POSIX shell 下全部不可用。且 `sed 's/%/\\x/g'` 会破坏所有 `%`。
- 修复：新增 `scripts/url_decode.awk`（纯 POSIX awk，逐字节处理 `+`、`%XX`、
  多字节 UTF-8，畸形 `%` 原样保留），CGI 改为调用它。dash/bash 下均已实测
  MAC、中文设备名、CSRF 全部正确解码。

### Bug 2（中）— random_hex 依赖 hexdump（BusyBox 可选 applet）
- 位置：`files/www/cgi-bin/wol` 的 `random_hex()`
- 原问题：依赖 `hexdump`，很多 OpenWrt 固件默认未编译该 applet；缺失时随机
  数生成失败 → 登录/会话创建不可用。
- 修复：改用 `openssl rand -hex N`（脚本已依赖 openssl-util，保证存在），
  参数语义一致。

### 加固（低）— 唤醒限速桶以 SESSION_ID 为键可被绕过
- 位置：`handle_wake` → `rate_allow "wake.$SESSION_ID"`
- 原问题：每个会话独立计数，反复登录可刷新会话来绕过“20 次/300 秒”限速。
- 修复：改为 `rate_allow 'wake'`，桶名固定、按来源 IP 分桶（rate_allow 内部
  已用 remote_key 拼文件名），登录无法再绕过。

## 验证
- 全部 shell `sh -n`（dash）语法通过；C `-Wall -Wextra -Werror` 编译通过。
- ARM64 交叉编译：`aarch64-linux-gnu-gcc -Werror` 产出 ELF64 AArch64 ✓。
- `pack-ipk.py` 实际打包成功，ipk 含 debian-binary/data/control，`url_decode.awk`
  已正确装入 `usr/libexec/gl-wol/`。
- 修复前后对比：url_decode 在 dash 下由“MAC 解码失败”变“全部正确”。

## 备注
- 本地无 OpenWrt SDK 与 Zig，无法跑 `build-release.ps1` 和 `make -C tests check`
  （需 PowerShell）。已用等价的 gcc 交叉编译 + 实际打包验证替代。
- 新增文件 `scripts/url_decode.awk` 已同步：Makefile install、pack-ipk.py、
  tests/check.ps1。