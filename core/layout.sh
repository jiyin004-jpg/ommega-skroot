#!/system/bin/sh
# 开机幂等补一件事：`/data/adb/ommega/ommegadata` 软链。
#
# 面板「保存并生效」要把配置写进 /data/misc/keystore/ommega/，写的是这个软链；
# 它只在 customize.sh 里建过，而手动解压 / 热更新 / 直接把新文件盖进老模块目录
# 都不会跑 customize.sh，缺了它面板一保存就 No such file or directory。
#
# 这里**不再**搬二进制、不再往 bin/ 复制 resetprop：运行文件只认模块目录
# `libs/<abi>/`，`bin/` 那套热更新布局已废弃。

STATE_DIR=/data/adb/ommega
# SKRoot 版把真实数据放在 /data/misc/ommega，再把上游约定的
# /data/misc/keystore/ommega 软链过去（见下面的「SKRoot Pro 兼容」段）。
DATA_ROOT=/data/misc/ommega

# 软链目标必须就是数据根。指向不对的软链不会报错，只会让面板写的配置落到程序
# 不读的地方（远程模式永远开不起来），所以这里不光补缺，指向不对也直接重建。
mkdir -p "$DATA_ROOT" 2>/dev/null
if [ ! -L "$STATE_DIR/ommegadata" ] || [ "$(readlink "$STATE_DIR/ommegadata" 2>/dev/null)" != "$DATA_ROOT" ]; then
  rm -f "$STATE_DIR/ommegadata" 2>/dev/null
  ln -s "$DATA_ROOT" "$STATE_DIR/ommegadata" 2>/dev/null
fi

# owner/组都给 keystore：keystore 域（keystore2 里的 TA）要落 remote_identity、
# atomic replace config.toml；root 侧的 daemon 和软件 TA 不受 DAC 限制。
# other 留 x：SKRoot 下 SOTER 宿主有时仍直接读这里，留一条能进去的路。
mkdir -p "$DATA_ROOT/logs" 2>/dev/null
chown keystore:keystore "$DATA_ROOT" 2>/dev/null
chown keystore:keystore "$DATA_ROOT/logs" 2>/dev/null
chmod 0771 "$DATA_ROOT" 2>/dev/null
# logs 用 sticky：app 域的 payload 要往这里写日志，不开 other 写它就落不下档；
# sticky 位拦住删掉 / 改名别人的文件。
chmod 1777 "$DATA_ROOT/logs" 2>/dev/null
# 标签保持 system_data_file / system_app_data_file：现在的 sepolicy.rule 都是按这两个
# 类型写的。隐藏靠的是父目录本身，外层就挡住了。
chcon u:object_r:system_data_file:s0 "$DATA_ROOT" 2>/dev/null
chcon u:object_r:system_app_data_file:s0 "$DATA_ROOT/logs" 2>/dev/null
# SOTER 料库（ASK / AuthKey / 墓碑）是几个域一起写的：keystore 域的 payload、
# hal_soter、system_app 宿主。这个文件一旦被写成 0644，不属同一 uid 的那几家就
# 只能读不能写，ASK/AuthKey 于是只活在内存里、重启即丢（导出 AuthKey 恒 -6）。
# 开机正一次，写的那一侧（soter_store）也已经统一落盘 0666。
if [ -f "$DATA_ROOT/soter_asks.json" ]; then
  chmod 0666 "$DATA_ROOT/soter_asks.json" 2>/dev/null
fi
# remote_identity 由 keystore 域（TA）写。预建好文件、属主给 keystore（1017），
# TA 只改内容不需要目录写权限。
if [ ! -f "$DATA_ROOT/remote_identity" ]; then
  : > "$DATA_ROOT/remote_identity" 2>/dev/null
fi
chown 1017:1017 "$DATA_ROOT/remote_identity" 2>/dev/null
chmod 0644 "$DATA_ROOT/remote_identity" 2>/dev/null

# ---- SKRoot Pro 兼容 ----
# ommega 的二进制在编译期写死了两个路径：
#   /data/adb/modules/ommega/libs/<abi>/ommega-inject —— 守护拿它找自己
#   /data/misc/keystore/ommega/...                    —— rpc.sock / 数据
# SKRoot 下模块装在 /data/<key>/modules/<id32>/，这两个路径都不存在，靠软链补。
#
# 另外守护启动后会把 uid 降到 keystore，但 SELinux 域还是 shell ——
# SKRoot 的 avc 放行只认 root-like（uid 0 + 全 caps），降权后就没了，
# 表现在建 rpc.sock 被 `avc: denied { create } unix_stream_socket` 直接拒。
# 所以 SKRoot 下让它保持 root（rpc.sock 的客户端是我们自己的注入器，不涉及 peer 校验）。
if [ "${SKROOT_MODE:-0}" = "1" ]; then
  # 守护保持 root：降权后它绑不了 socket（avc 只对 root-like 放行），
  # binder 线程池初始化也会直接 abort。AAID 那一步改成本地从 packages.list 造，
  # 不再依赖只有 Keystore/Credstore 能调的 system provider。
  export OMMEGA_KEEP_ROOT=1
  mkdir -p /data/adb/modules /data/misc/keystore 2>/dev/null
  # 直接指到 OmmegaCore：keymint / injector / 脚本都按
  # `/data/adb/modules/ommega/libs/<abi>/...` 找自己。指到私有目录时还得在私有目录里
  # 再建一条 `libs` 软链，SKRoot 每次开机可能换私有目录、软链就丢，注入器于是报
  # `injector binary not found`。指到 OmmegaCore 没有这个中间层。
  ln -sfn "$MODDIR" /data/adb/modules/ommega 2>/dev/null
  # 兼容仍然读私有目录下 libs 的旧逻辑；失败不影响上面的主路径。
  ln -sfn "$MODDIR/libs" "$MODROOT/libs" 2>/dev/null
  # /data/misc/keystore/ommega 必须是软链；万一被谁建成了真目录，先把里面的东西
  # 挪进数据根（同名文件以数据根里已有的为准），再换成软链。
  if [ -d /data/misc/keystore/ommega ] && [ ! -L /data/misc/keystore/ommega ]; then
    for _f in /data/misc/keystore/ommega/*; do
      [ -e "$_f" ] || continue
      _b=$(basename "$_f")
      [ -e "$DATA_ROOT/$_b" ] || mv -f "$_f" "$DATA_ROOT/$_b" 2>/dev/null
    done
    rmdir /data/misc/keystore/ommega 2>/dev/null
  fi
  ln -sfn "$DATA_ROOT" /data/misc/keystore/ommega 2>/dev/null
  mkdir -p "$DATA_ROOT/logs" 2>/dev/null
  [ -f "$DATA_ROOT/logs/keymint.log" ] || : > "$DATA_ROOT/logs/keymint.log" 2>/dev/null
  chown keystore:keystore "$DATA_ROOT/logs/keymint.log" 2>/dev/null
  chmod 0666 "$DATA_ROOT/logs/keymint.log" 2>/dev/null
  chmod 1777 "$DATA_ROOT/logs" 2>/dev/null
fi
