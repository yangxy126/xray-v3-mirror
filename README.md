# Xray 非官方 GOAMD64=v3 自动构建镜像

定时检查 [XTLS/Xray-core](https://github.com/XTLS/Xray-core) 上游，发现新版本就用 `GOAMD64=v3` 重新编译，并自动发布到本仓库的 Releases。

> 官方不提供 v3 构建（他们测过，认为收益不明显）。这个仓库就是给"想自己试一下 v3"的人用的。
> **非官方产物**，与 XTLS 团队无关，问题请提到本仓库。

## 工作流程

```
cron(每 12h) ──► 查上游 releases/latest
                 │
                 ├─ 有新版正式 tag，且本仓库还没有该 release ──┐
                 │                                            │
                 └─ 没有新正式版 ──► 查 main HEAD ──► 变了？ ──┤
                                                              ▼
                                              build.yml：4 个 amd64 目标交叉编译
                                              （linux/windows/freebsd = v3）
                                                              │
                                                              ▼
                                              打包 zip + sha256 → 发布 release
```

- 正式版：tag 与上游一致（如 `v26.11.9`），发布为 **latest**。
- main 分支：滚动更新一个叫 `nightly` 的 **prerelease**，不会顶掉 latest。
- 同一 commit 不重复构建；`concurrency` 保证不会两个 run 同时写 release。

## 部署（约 3 分钟）

1. 在 GitHub 新建一个空仓库（public 最省事，Actions 不限时长）。
2. 把本目录推上去：

   ```bash
   cd xray-v3-mirror
   git init -b main
   git add .
   git commit -m "init: xray v3 auto build"
   git remote add origin git@github.com:<你的用户名>/xray-v3-mirror.git
   git push -u origin main
   ```

3. 仓库 **Settings → Actions → General → Workflow permissions** 选
   **Read and write permissions**（否则 `gh release create` 会被拒）。
4. **Actions → sync → Run workflow**，手动跑一次验证链路。

之后就不用管了。想立刻重跑：Actions 里再点一次，`mode` 选 `nightly` 可强制重建 main。

## 目录

| 文件 | 作用 |
| --- | --- |
| `.github/workflows/sync.yml` | 轮询上游、判断"该不该编"，调用 build |
| `.github/workflows/build.yml` | 可复用工作流：矩阵编译、打包、发布 |
| `scripts/build-local.sh` | 本地手动编一个 v3 版本，用来先验证 |

## 产物

| Release 资源 | 目标 | 架构级别 |
| --- | --- | --- |
| `Xray-linux-64-v3.zip` | linux/amd64 | **v3** |
| `Xray-windows-64-v3.zip` | windows/amd64 | **v3** |
| `Xray-macos-64-v2.zip` | darwin/amd64 | v2（Rosetta 兼容考虑） |
| `Xray-freebsd-64-v3.zip` | freebsd/amd64 | **v3** |

每个 zip 旁边都有 `.sha256`。包内包含：`xray`（或 `xray.exe`）、`geoip.dat`、`geosite.dat`、`wintun.dll`（仅 Windows）、`LICENSE`、`LICENSE-Wintun.txt`、`README.txt`。

> geo 数据来自上游同源的 [XTLS/Xray-rules-dat](https://github.com/XTLS/Xray-rules-dat) `release` 分支，与官方发布包一致。

## 直接下载（仓库是 public，无需 token）

### EdgePilot 配套版

`edgepilot-v*` 标签发布 Linux amd64 v3 补丁版，供 EdgePilot 使用。它支持业务会话排空和 Burst 备用探测。Release 包含 `Xray-edgepilot-linux-64-v3.zip`、对应的 SHA-256 清单和 `xray-release.json`。普通镜像继续使用原来的标签和下载地址。

配套版从 `edgepilot-v26.11.9-r3` 起通过专用 RPC `GetEdgePilotRules` 和 `GetEdgePilotBurstStatus` 提供原生读回。路由读回包含实际选择器、备用出站和覆盖项。Burst 读回包含保留样本的轮次、完成时间、RTT 和探测目标。二进制的 `version` 输出包含 `EdgePilot readback v1`，发布清单包含 `"readback": 1`。

r4 将 XHTTP ECH 查询绑定到拨号取消，并与其他出站的客户端创建解耦。动态出站退役时释放对应复用池，已建立的业务会话继续传输。

r6 新增 `EdgePilot control v1`，在回环接口上通过 `ListOutboundTags`、`AddOutbound` 和 `ReplaceRouting` 查询出站标签、添加出站和替换路由。配套控制器要求同时支持原生读回、双入口和控制 v1。

**自动跟版**每天北京时间 08:41 检查上游最新正式版。上游版本已由同版或更新的 EdgePilot 发布覆盖时，检查结束。发现新版后，工作流从已经维护的版本中取六份补丁（业务会话排空、Burst 备用探测、轮次清理、原生读回、XHTTP 运行时修复及控制 v1），固定新版源码提交与归档 SHA-256，沿用已固定的规则数据，再应用补丁、运行测试并构建 Linux amd64 v3。

构建验收通过后，工作流把补丁和 `sources.env` 写入 `main` 的 `patches/v<版本>/`，创建 `edgepilot-v<版本>` 标签并发布附件。补丁应用、测试或构建失败时，GitHub Actions 标记失败，不创建新版本。若只是发布附件失败，下次检查可继续使用已保存的补丁与标签。

在 **Actions → Build EdgePilot Xray → Run workflow** 可以立即检查。勾选 `verify_only` 会对当前上游正式版重新走补丁、测试和打包流程，产物留在该次 Actions 运行中。如果新版需要手工调整补丁，将六份补丁和 `sources.env` 放入对应版本目录，通过合并请求测试后可手动触发跟版。为同一上游版本发布修订时，使用 `patches/v<版本>-r<修订>/` 和 `edgepilot-v<版本>-r<修订>` 标签。

### 普通版

```bash
# 最新正式版
curl -LO https://github.com/yangxy126/xray-v3-mirror/releases/latest/download/Xray-linux-64-v3.zip
curl -LO https://github.com/yangxy126/xray-v3-mirror/releases/latest/download/Xray-linux-64-v3.zip.sha256
sha256sum -c Xray-linux-64-v3.zip.sha256
```

nightly 把 URL 里的 `latest` 换成 `download/nightly`。

## 验证

```bash
# 确认这个包确实是 v3
go version -m ./xray | grep GOAMD64
# 没装 Go：
strings xray | grep -m1 GOAMD64=

# 校验完整性
sha256sum -c Xray-linux-64-v3.zip.sha256
```

运行时报 `Illegal instruction` = CPU 不支持 AVX2，换官方 v1 包。

## 自定义

- **只追正式版**：`sync.yml` 里把"追 main"那段删掉，或手动跑时选 `stable`。
- **调整频率**：当前每 12 小时（UTC 00:17 / 12:17，即北京时间 08:17 / 20:17）检查一次；改 `cron` 即可，例如 `"17 3 * * *"`（每天一次）。注意 GitHub 对高频 cron 有滥用判定，15–30 分钟比较稳妥。
- **加/减平台**：编辑 `build.yml` 的 `matrix.include`，一行一个目标。
- **改成 v2（更兼容）**：把 amd64 那几行的 `goamd64: v3` 改成 `v2`，同时改 `asset` 名字和 README/说明里的文案。
- **不要 nightly**：把 `sync.yml` 里 `tag=nightly` 那个分支删掉即可。

## 注意事项

1. **v3 是硬要求**：Haswell(2013)/Excavator(2015) 以下、或虚拟机 CPU 模型没暴露 AVX2 的，二进制会直接崩。只给自己用、且确定机器支持再上。
2. **定时任务会被自动停用**：仓库连续 60 天没有提交活动，GitHub 会暂停 `schedule`。保持一次手动运行或偶尔提交即可（这是 GitHub 的既定行为，不是本仓库的 bug）。
3. **Actions 计费**：public 仓库的标准 runner 不计分钟数；将来若改回 private，每次约 4 个 job × 1–2 分钟。
4. **构建机是 `ubuntu-latest`**，全部交叉编译（`CGO_ENABLED=0`），不依赖目标平台。
5. **许可证**：Xray-core 是 MPL-2.0，重新分发二进制需保留 `LICENSE`（工作流会自动打进包里），并保证对应源码可得（上游仓库 + 本仓库的构建脚本已满足）。Wintun 的许可证也一并打包。
6. **构建参数与官方一致**：`-trimpath -buildvcs=false -gcflags="all=-l=4" -ldflags="-s -w -buildid="`，唯一区别就是 amd64 的 `GOAMD64`。

## 为什么不是 fork + 改 workflow

fork 也可以，但 fork 的 `schedule` 同样要轮询，且默认不启用；好处是能直接看代码差异。本方案把上游当外部依赖克隆，仓库更干净，换源/换 tag 也容易。两种都行。

## 本地先试一下

```bash
chmod +x scripts/build-local.sh   # 从 Windows 上传时记得补执行位
./scripts/build-local.sh v26.11.9   # 或 main
# 产物在 ./dist/xray
```
