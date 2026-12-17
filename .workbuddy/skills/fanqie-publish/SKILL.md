---
name: fanqie-publish
description: 把《册上有名》（原《账比命硬》）的本地正文章节/短故事发布到番茄小说网作家后台（账号"北窗无雪"，作品《册上有名》）。支持：单章与多章批量、发布或存草稿（默认存草稿）、是否使用AI可选（默认是）、未登录扫码兜底、改已发布正文、失败自动重试、短故事通道。当用户要求"发布第X章到番茄""把044到050发上去""存草稿""改第X章正文""发短故事""登录番茄"时使用。
agent_created: true
---

# 番茄发布（《册上有名》专属，原《账比命硬》）

## 概述

把本地 Markdown 正文转成番茄纯正文，通过浏览器自动化（`wb-agent-browser`）登录作家后台完成发布/存草稿/改正文/短故事。含本项目实际踩过的全部坑点。

## 何时使用 / 意图判定（重要）

**按用户的措辞决定动作，不要凭习惯**：

| 用户说法 | 动作 |
|---|---|
| "发布第51章""把044到050发上去""提交""上线" | `--mode=publish` 真发布 |
| 只给章节号/文件、说"传到后台""弄上去""存一下"、**没说"发布"** | `--mode=draft` 存草稿（**默认**） |
| "改第49章正文""把第X章正文换成这个" | `modify` 改已发布正文 |
| "发个短故事""短故事《标题》" | `short` 短故事通道 |
| "登录番茄""我扫码了" | `login` / `wait-scan` |

脚本默认 `MODE=draft`、`AI=yes`；发布必须显式 `--mode=publish`。

## 前置条件（每次会话先做）

1. **浏览器技能**：`~/.workbuddy/skills/wb-agent-browser`。Windows 下 setup.sh 若报符号链接 `Operation not permitted`，手建包装脚本：
   ```bash
   cat > ~/.wb-agent-browser/bin/agent-browser <<'EOF'
   #!/usr/bin/env bash
   exec "$HOME/.wb-agent-browser/node_modules/.bin/agent-browser" "$@"
   EOF
   chmod +x ~/.wb-agent-browser/bin/agent-browser
   ```
2. **会话保活**（daemon 跨命令被回收，登录态会丢）——后台常驻任务保活：
   ```bash
   # run_in_background=true
   cd <wb-agent-browser> && SESSION="fanqie-<前缀>" && \
     bash scripts/run.sh --session "$SESSION" --idle-timeout 0 open "https://fanqienovel.com/main/writer/book-manage" && \
     while true; do sleep 30; done
   ```
3. **登录**（技能自动判定）：先跑 `fq.sh login`，已登录输出 `LOGIN_OK`；未登录自动切扫码、截图二维码，输出 `WAIT_SCAN:<路径>`——把该图呈现给用户扫码，用户回复后跑 `fq.sh wait-scan` 确认。也可传 Cookie 文件给 `login` 快捷注入（用完删除）。

## 统一入口

所有操作走 `scripts/fq.sh`（已 `source scripts/lib.sh`）。**所有命令都带 `--session <会话名>`**（与保活任务同名）。

```bash
cd <项目>/.workbuddy/skills/fanqie-publish

# 1) 登录（未登录自动给二维码）
bash scripts/fq.sh login --session <SESSION> [cookie文件]
bash scripts/fq.sh wait-scan 180 --session <SESSION>     # 用户扫码后确认

# 2) 单章：发布 / 存草稿（默认草稿）
bash scripts/fq.sh publish 051 "答一声在" <源md> --mode=draft|publish --ai=yes|no --retry=2 --session <SESSION>

# 3) 批量（起止三位章号，从 04_正文/卷二_朔京风云 自动取文件与标题）
bash scripts/fq.sh batch 044 050 --mode=publish --ai=yes --session <SESSION>

# 4) 改已发布正文（章管页按章号定位编辑入口 -> 清空 -> 注入 -> 提交）
bash scripts/fq.sh modify 049 <源md> --ai=yes --session <SESSION>

# 5) 短故事通道
bash scripts/fq.sh short "故事名" <源md> --mode=draft|publish --ai=yes --session <SESSION>
```

> 参数 `--mode X` / `--session X` 空格形式与 `--mode=X` 等号形式都支持。

## 七项能力对照

1. **是否AI可选**：`--ai=yes|no`（默认 yes）。`pub_drive.js` 按目标值勾选并校验选中态，选不到目标值即 `*_ABORT` 中止，绝不带着错误声明提交。
2. **未登录扫码兜底**：`login` 检测登录态；未登录切"扫码登录"→截图二维码→`WAIT_SCAN`→用户扫→`wait-scan` 轮询确认。Cookie 注入为快捷路径。
3. **单章/批量**：`publish` 单章，`batch 起 止` 批量（章号三位、自动取文件/标题、逐章重试）。
4. **发布 vs 草稿**：说"发布"才 `--mode=publish`；否则默认 `--mode=draft`。草稿分支点编辑器"存草稿"按钮（不进发布弹窗）。
5. **改已发布正文**：`modify` 从章管页按章号找 `?enter_from=modifychapter` 编辑链接→打开→清空正文→注入→下一步→弹窗提交。**注意**：番茄审核时段 7:00–24:00 外，已发布章节锁定不可改；夜间提交会排队到次日上午。
6. **失败重试**：`--retry=N`（默认 2）。每次失败重开流程；`*_ABORT`/终态单独判定。**"停止≠失败"**：确认提交后进程中断，章节可能已实际受理——先用 `verify_chapter`（lib.sh）核查列表，再决定是否补发，切勿盲目重发造成重复。
7. **短故事通道**：`short` 走 `/main/writer/short-manage`→新建短故事→填名称+正文+AI。发布模式下**自动选分类**：`list_categories.js` 运行时动态抓取页面所有分类/辅助标签可选项（小说/短故事通用、不写死），`auto_category.py` 按标题+正文关键词打分匹配，点击真实存在的主分类（1个）+辅助标签（最多3个）；无分类 UI 的页面自动跳过。短故事 >6000 字有机会签约。
   - 想只看某页有哪些可选项：`eval --stdin < scripts/list_categories.js`，返回 `allOptions`（全部）/ `groups`（主分类组+标签组）/ `active`（已选）。
   - 关键词规则在 `scripts/auto_category.py` 的 `RULES`（主分类）/`TAG_RULES`（辅助标签），可按需增删词条；`--main=历史古代` 可强制主分类，`--max-tags=N` 改辅助标签数。

## 项目铁律（本项目口径）

- **章节序号三位数**，与文件名一致：`042` 不能写 `42`。标题框只填纯标题，序号框填阿拉伯数字（填"第NNN章"会报"章节序号只支持阿拉伯数字"）。短故事无序号，填故事名称。
- **分卷**：卷一001–030 / 卷二031–115 / 卷三116–225 / 卷四226–345；后台名形如"第二卷：朔京风云"。
- 正文必须全文一致；后台字数≠本地字数（不计段落空行）是口径差异。
- 智能纠错把设定地名（如"废营"）判错字时，点"忽略全部"保留原文，绝不替换。
- 全面检测次数稀缺，一律选"仅基础检测"。

## 弹窗顺序（实测，循环判断勿写死）

下一步 →（有智能纠错先忽略）→ 错别字确认（若有，点提交）→ 内容检测方式（选仅基础检测）→ 发布设置（按 `--ai` 勾选并校验→确认提交）。不同章可能跳过某步。

## 核验

`verify_chapter <章号>`（lib.sh）读章管列表：`第NNN章 标题 | 字数 | 错别字0 | 已发布/审核中 | 时间`。新提交短暂"审核中/字数-"属正常（临近 24:00 排队到次日上午），审核通过后自动上架，章节不丢。

## 坑点速查

| 现象 | 原因 | 处理 |
|---|---|---|
| 每跨命令页面回 about:blank | daemon 被回收 | 后台常驻保活 + `--idle-timeout 0` |
| `login` 误判未登录 | open 被"离开页面"弹窗拦截 | `dismiss_leave_modal` 已加；确认 `--session` 正确 |
| 用户扫码后这边没登录 | 扫的是自己浏览器，与隔离会话不通 | 用 Cookie 注入，或确保在同一受控浏览器扫码 |
| 序号报"只支持阿拉伯数字" | 序号框填了"第NNN章" | 序号框填 `NNN`，标题框填纯标题 |
| fill 正文无效 | ProseMirror 富文本 | `ClipboardEvent('paste')` 注入（`make_paste_js.py`） |
| paste 为空 / body txt Permission denied | shell sed 重定向受限 | 已改为 Python 直接读 md（`--md` 去标题行） |
| 提交卡"错别字未修改" | 设定地名被判错字 | 点"忽略全部"，保留原文 |
| 批量长章超时中断 | 单章长+弹窗多 | 先 `verify_chapter` 核查是否已受理，再单独补走，勿重发 |
| 已发布章改不了 | 审核时段外锁定 | 等次日 7:00–24:00 再改 |

## 资源

- `scripts/fq.sh`：统一 driver（login/wait-scan/publish/batch/modify/short）。
- `scripts/lib.sh`：公共库（会话封装、登录判定、扫码兜底、列表核验、正文生成）。
- `scripts/pub_drive.js`：弹窗处理器（AI 目标值由 sed 注入 `__AI_TARGET__`）。
- `scripts/make_paste_js.py`：正文→ProseMirror 注入 JS（`--md` 自动去标题行）。
- `scripts/list_categories.js`：通用探针——动态抓取当前页所有分类/辅助标签可选项（小说/短故事）。
- `scripts/auto_category.py`：按标题+正文关键词打分，生成"动态抓取+自动点选分类"的 JS。
- `scripts/publish_one.sh`：旧调用兼容封装（转发 fq.sh publish）。
- 依赖技能：`wb-agent-browser`（`~/.workbuddy/skills/wb-agent-browser`）。
