> **这是个人的 Rime 配置备份仓库，不是雾凇拼音（rime-ice）官方仓库。**
> 内容主体取自 [iDvel/rime-ice](https://github.com/iDvel/rime-ice)，遵循 GPL-3.0（见 [LICENSE](./LICENSE)）；
> 另含本人的定制补丁、一个释义滤镜 Lua 脚本和 CC-CEDICT 词典；上游的方案说明与词库文档见 [iDvel/rime-ice](https://github.com/iDvel/rime-ice)。

## 个人仓库说明

### 这是什么

本机在用的 Rime 用户目录快照（Windows + 小狼毫 Weasel 0.17.0），用来在新机器上还原成同一套输入体验。仅保留雾凇全拼，支持中英文混输。

### 仓库独有、上游没有的文件

| 文件 | 作用 |
| --- | --- |
| `default.custom.yaml` | 标点全部半角化，覆盖 `punctuator` 的 `half_shape` / `full_shape` 两套映射 |
| `rime_ice.custom.yaml` | 默认中文、关闭 Emoji 候选、默认半角标点，并接入词典释义滤镜、进制转换和整数边界查询 |
| `weasel.custom.yaml` | VS Code Dark+ 黑底配色、竖向候选、字号与行高压缩 |
| `lua/dict_comment_filter.lua` | 候选旁显示 CC-CEDICT 中英释义的滤镜（<kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>E</kbd> 开关） |
| `opencc/cedict.json`、`cedict.txt`、`cedict.ocd2` | 上述滤镜用的 CC-CEDICT 词典。`cedict.json` 的 dict 类型是 `ocd2`，所以 `.ocd2` 必须一起提交 |
| `custom_phrase.txt` | 自定义短语 |

### 进制转换（中文模式）

重新部署后，输入前缀加非负整数，选择候选即可输入转换结果：

| 输入 | 转换结果示例 |
| --- | --- |
| `hexFF` | 无符号十进制 `255`、有符号 8 位十进制 `-1`、二进制 `0b11111111` |
| `hexFFFF` | 无符号十进制 `65535`、有符号 16 位十进制 `-1`、二进制 `0b1111111111111111` |
| `dec255` | 十六进制 `0xFF`、二进制 `0b11111111` |
| `bin1010` | 十进制 `10`、十六进制 `0xA` |

前缀使用小写；十六进制数字的 A–F 大小写均可。只支持整数，最多 64 位，转换时不会损失大整数精度。`hex` 输入最高位为 `8`–`F` 时，还会按十六进制位数推断补码位宽并提供有符号十进制候选。使用空格或回车可上屏当前候选。功能由 `lua/base_converter.lua` 和 `lua/base_converter_processor.lua` 提供，在 `rime_ice.custom.yaml` 中接入。

### 在新机器上还原（Windows + 小狼毫便携版）

1. 安装小狼毫（本仓库已在 0.17.0 上验证）；以下部署命令需在小狼毫安装目录执行。
2. 指定用户目录。便携版就是靠这个注册表项找到用户目录的，不设则使用默认的 `%APPDATA%\Rime`：
   ```bat
   reg add "HKCU\SOFTWARE\Rime\Weasel" /v RimeUserDir /t REG_SZ /d "D:\Soft\21_rimer_app\my_rime_user" /f
   ```
3. 把仓库克隆到该目录（目录必须是空的）：
   ```bash
   git clone https://github.com/canyan-max/rime-config.git "D:/Soft/21_rimer_app/my_rime_user"
   ```
   git 不读取 Windows 的系统代理设置。需要走代理时，在本仓库内执行（端口换成你自己的）：
   ```bash
   git config http.proxy http://127.0.0.1:7897
   ```
4. 推荐配置 clean 过滤器，这样 Weasel 重写补丁文件头部时不会污染 `git status`：
   ```bash
   git config filter.rimecustom.clean "sed -e '/^customization:/,/^[^[:space:]]/{/^customization:/d;/^[[:space:]]/d;/^$/d}'"
   ```
   不配置也能正常使用，只是每次用「输入法设定」改动设置后 `git status` 会多出改动。
5. 部署一次。`build/` 不在仓库里（73 MB 编译产物），需要重新编译 44 MB 词库，首次要等几十秒到几分钟：
   ```bat
   start_service.bat
   WeaselDeployer.exe /deploy
   ```

正常使用无需安装 Go、make 或运行仓库的词库构建脚本。首次还原或更新本仓库时，按下面的命令检查本地语法模型并重新部署。

### 拉取更新并启用本地语法模型

在仓库根目录用 PowerShell 7 执行，先确认 `git pull` 成功，再运行安装脚本：

```powershell
git pull --ff-only
pwsh -File .\others\script\install-local-grammar.ps1 -Deploy
```

本仓库已启用万象简体语法模型，配置来自雾凇的 `others/recipes/grammar.recipe.yaml`，用于增强整句候选排序。模型约 391 MB，下载后在本地运行，不需要 API Key。模型本体不进入 Git，**只执行 `git pull` 不会下载模型**。脚本会下载并校验本次验证的模型大小及 SHA-256；已有相同模型时跳过下载，再重新部署。临时下载文件默认保存在 `D:\codex-temp\rime-local-grammar-install`，没有 D 盘时可用 `-TempRoot` 指定其他临时目录。

脚本要求当前小狼毫用户目录就是这个仓库目录，并从运行中的 `WeaselServer.exe` 查找部署器。如果小狼毫没有启动，可通过 `-DeployerPath '实际安装目录\WeaselDeployer.exe'` 指定。已在 Weasel 0.17.0 / librime 1.13.1 上验证；其他机器需要支持 octagram 的 Rime 引擎。个人学习记录不随 Git 同步，因此初始配置和模型相同，也不保证候选排序完全一致。

模型来源：[万象 LTS 发布页](https://github.com/amzxyz/rime-wanxiang-data/releases/tag/LTS)。本次模型 SHA-256：`e9ddd501b7d536bc5ea1346f8f900ae49a719a05be349e0a17cb27e717143ca5`。如果上游替换了 LTS 文件，脚本会停止安装并报告摘要不匹配，避免静默换成其他模型。

中文模式下可输入 `u16max`、`i32min` 等查询 8/16/32/64 位整数边界；`us`、`ms`、`om` 分别提供 `μs`、`ms`、`Ω` 候选。资源管理器和配置中列出的开发工具默认 ASCII 模式，可按 Shift 临时切换中文。

### 不会随仓库一起还原的东西

- `build/`：部署产物，重新部署即可生成。
- `wanxiang-lts-zh-hans.gram`：本地语法模型，用上述脚本下载并校验。
- `rime_ice.userdb/`：打字积累的学习记录与自造词（词频自适应）。想连它一起还原，就在停止 WeaselServer 后整目录拷贝。
- `installation.yaml`、`user.yaml`：本机安装标识与构建时间戳，Rime 会重新生成。

### 维护提示

- 所有 `*.custom.yaml` 都会入库（`.gitignore` 不再忽略它们），新建的补丁不会被静默漏掉。
- 上游 `.gitignore` 里的 `*private*` 是全局通配：路径中带 `private` 的文件都会被忽略，别用它当词库名。
- 若某个补丁文件**第一次**被写入 `customization:` 头部（或小狼毫升级导致版本号变长），`git status` 会脏一次；跑一下 `git add -A` 即恢复干净，且不会暂存任何内容。
- 修改词库后按上游约定运行 `make -C others/script/ build`；提交信息使用 Conventional Commits。

### 跟随上游更新（可选）

上游雾凇拼音更新词库时，用 `others/script/update-from-upstream.ps1` 同步：

```powershell
pwsh -File others/script/update-from-upstream.ps1 -DryRun   # 先看会改什么，不改任何文件
pwsh -File others/script/update-from-upstream.ps1 -Commit   # 应用并提交，然后 git push
```

- 只同步 Rime 读取的内容（方案、词库、词典、`others/` 资源）。**永远不会覆盖**：`README.md`、`AGENTS.md`、`.gitignore`、`custom_phrase.txt`，以及你独有的三个 `*.custom.yaml` 补丁、`lua/dict_comment_filter.lua`、`opencc/cedict.*`。
- 用 `--depth=1` 只抓上游最新一次提交（约 40 MB；上游完整历史约 247 MB）。远端 `upstream` 是本机 git 配置、**不随仓库分发**，脚本会自动补上。
- 同步后**不需要** `make build`（上游提交的词库已经是排序去重后的结果），重新部署一次即可。
- 同步会覆盖 `cn_dicts/`、`en_dicts/`、`*.schema.yaml`、`default.yaml`、`weasel.yaml` 等被手改过的上游文件 —— 想保留就先提交，同步后用 `git diff` 复查。
- 脚本要求工作区干净（已跟踪文件无未提交改动），否则会直接退出，避免把同步和你的改动混在一起。
