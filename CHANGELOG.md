# 更新日志

## 1.0.13

- 基于 ommega 1.8.1 热修包（`versionCode 1008174`、提交 `0508e97`）重打，同步新的 `ommega-inject`（包含未跟踪 `BC_ACQUIRE_DONE` 的 completion 队列修复）、新的 `ommega-policy`（含 Android 16/17 policycap 兼容）以及 `adbrd` / `resetprop`。
- 模块外壳脚本与 1.0.12 相同，无逻辑改动。

## 1.0.12

- 修复 Android 16/17 上 `ommega-policy` 解析失败导致 SELinux 规则一条都没应用的问题：内核 policy 新增了 `netif_wildcard`、`genfs_seclabel_wildcard`、`functionfs_seclabel` 三个 capability，旧 libsepol（3.7）的 `validate_policycaps` 遇到未知位会整份拒绝。补上名字表后 `--live --apply` 恢复正常。
- SKRoot 下 KeyMint 守护/HAL 跑在 `shell` 域，补上它对数据根的 `lock/write/create/rename/unlink` 等权限；此前即使规则能应用，keymaster.db 也会每 100ms 刷一条 `avc: denied { lock }`，KeyMint 实际不可用。
- 补 Android 16/17 的 `system_app_36` / `platform_app_36` / `priv_app_36` 域，避免 SOTER 宿主连 RPC socket 被拒。
- `sepolicy.rule` 里 `sysfs_net` 的「一个 allow 写多个类」改成两条，配合 `ommega-policy` 的语法。
- 修复 `service.sh` 的 `OMMEGA_POLICY_RUNTIME=1 ommega_apply_sepolicy ...` 在部分 Android sh（mksh）下变量前缀没进函数，service 阶段实际跳过了自带工具；改成显式 `export`。
- `/data/adb/modules/ommega` 直接指向 `OmmegaCore`：SKRoot 每次开机可能换模块私有目录，旧的「私有目录 + libs 软链」会丢，注入器报 `injector binary not found`。`daemon-injector` 也加了 `readlink -f` 兜底。
- 同步 ommega 主仓库的 vendor/policy 修复；打包用新的 `ommega-policy`。

## 1.0.11

- 同步 A 端 1.8.1：`keymint` 与 `ommega-inject` 已合并为单一二进制 `ommega-inject`（`--daemon` 跑 KeyMint 守护，默认走注入器）。旧版本仍按 `libs/<abi>/keymint` 查找和启动，A 端新包已不再提供该文件，导致模块装好后守护起不来、面板看着正常但认证全部失败。
- `build.py`：必需二进制改为 `ommega-inject / resetprop / ommega-policy`，打包自检同步改查 `ommega-inject`。
- 同步 1.7.17～1.8.1 的脚本改动：新的 SOTER 宿主接管判定、StrongBox HAL 收敛、独立 `ommega-inject` 启动器（memfd 伪装）、sepolicy 规则收敛（permissive 域收敛 + 明确的 allow）、`layout.sh` 的 SELinux 标签与 `remote_identity` 预建。
- `soterta.sh` / `adbr-daemon.sh` / `daemon-injector` 的模块目录默认值改成从脚本自身路径推导，SKRoot 下不依赖 `/data/adb/modules/ommega`。
- `layout.sh`：兼容旧布局 —— 如果 `/data/misc/keystore/ommega` 被建成了真目录，会先把内容并回数据根再换成软链；数据根仍在 `/data/misc/ommega`，旧配置与 keybox 不用迁移。
- 面板同步 1.8.1 新版界面；重新接回 SKRoot 的 `window.OMMEGA_MODDIR` 与 `ksu-shim.js`，`resetprop` 仍取模块内 `bin/resetprop`。

## 1.0.10

- 同步 A 端 1.7.16 二进制：远程不可用而调用方自带证明密钥时不再硬失败丢 `-1000`（落本地用 keybox 出证）；本地模式下私钥在 B 端的那把证明密钥不再拿去本地签名。

## 1.0.9

- `sepolicy_apply.sh`：模块自带的 `ommega-policy` 改成永远第一优先，不再先信管理器的工具。理由不是「自家的好用」，而是它不依赖管理器的返回值 —— 它自己写 `/sys/fs/selinux/load`，写完还能用 `--check` 自己复核。实测过的反例：SKRoot 那层 `ksud sepolicy apply` 回 0 但一条规则都不落；KernelSU 1.4.5 上也出现过 apply 完 avc 照旧。
- 顺序现在是：自带 → ksud → magiskpolicy，每一步都复核，缺了就继续往下走；末尾重复的 bundled 分支去掉。

## 1.0.8

- adbr 面板开关在 SKRoot 下不再是死的：`service.sh` 去掉 `SKROOT_MODE` 限制，`adbr-daemon.sh` 在 SKRoot 下也会跑。
- `adbr-daemon.sh` 加了 SKRoot 分支：不主动 `ensure_adbd_tcp`（走 `setprop`，这类环境里被拦），开关关掉时只杀模块目录里那份 adbrd（别处装的保留），也不再动 adbd / USB 调试。

## 1.0.7

- `soterta.sh`：原厂 SOTER HAL 停不掉的环境（`setprop ctl.stop` 被拦，SKRoot 上直接回 `Failed to set property`）不再每轮重试，落一个标记后只看自己的 AIDL 名字在不在 —— 旧逻辑每 5 秒停一次、日志被打满，而原厂根本没停。

## 1.0.6

- 修掉 `soterta.sh` 的单实例锁：部分环境里 `flock` 对任何 fd 都回 EBADF（不是「被别人占」），旧写法 `flock -n 9 || exit 0` 让脚本每一轮都静默退出，SOTER 一次都没接管过。现在先探测 flock 能不能用，不能用退回 `mkdir` 目录锁。
- 补上 SOTER 软件 TA 注册服务名需要的 SELinux 规则：`vendor.qti.hardware.soter.ISoter/default` 在 servicemanager 里映射到 `vendor_hal_soteraidl_service`，还要允许 servicemanager 读调用方的 `/proc/<pid>/attr/current`（`getpidcon` 失败会让 sctx 变成空串，检查照样报 “SELinux denied for service.”，permissive 下也一样）。
- 同步 A 端 1.7.15 的 keymint，并带上远程回落的两处修复：远程不可用而调用方自带证明密钥时不再硬失败丢 -1000，改为落本地用 keybox 出证；本地模式下遇到私钥在 B 端的那把证明密钥也不再拿它去本地签名。

## 1.0.5

- 修复 SKRoot 下 SELinux 规则没真正进内核的问题：`ksud sepolicy apply` 在这类环境里返回 0，但规则一条都没落，之后 payload 在 keystore2 里权限不足（连自己的日志都写不进），出证请求全部透传给系统 keymint，应用侧表现为 `-74 ATTESTATION_KEYS_NOT_PROVISIONED`。现在 `SKROOT_MODE=1` 时直接调模块自带的 `ommega-policy --live --apply`，ksud / magiskpolicy 两条候选不再参与。

## 1.0.4

- 工程模式的「Attestation 全量功能测试」现在能通过；
- 本地出证时按调用方要求带上 ID 认证信息，和系统原生行为一致；
- 同步 A 端 1.7.14 二进制。
