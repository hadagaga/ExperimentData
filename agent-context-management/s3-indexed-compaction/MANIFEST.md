# S3 索引化压缩离线实验 — MANIFEST (X0)

> 生成时间：2026-12-09  
> 状态：X0（冻结输入、消息/存储审计、E0 自然回放核验）已完成；**零生产代码改动，零新增 LLM API 请求**。  
> 协议依据：《Harness S3：索引化上下文压缩设计》《Harness S3：索引化压缩离线实验方案》（v0.1）

---

## 1. 代码版本与压缩配置快照

| 项目 | 值 |
|---|---|
| 当前 Git Commit (`HEAD`) | `e84a6ad`（S2 中间基线，保留原生视觉支持） |
| Baseline V0 Tag (`baseline-20261209`) | `05dbb44`（注：标签对象 SHA `a0e0361`） |
| `baseline-20261209..HEAD` 在 `compaction/`、`store/`、`config/` 差异 | **无差异**（仅 `internal/agent/loop.go` 与 `loop_test.go` 有 S2 视觉改动） |
| 默认模型（日志 `llm.request_done` 实测） | `deepseek-flash` |
| `ContextWindow` / `MaxOutputTokens` / `KeepRecent` | `256000` / `8000` / `8` |
| `effectiveWindow` / `buffer` / `autoThreshold` | `248000` / `13000` / `235000` |
| `microThreshold` / `microMinSavings` | `60000` / `15000` |
| `microKeepRecent` / `microMinClearBytes` | `5` / `500` |
| `maxTurnGrowth` / 预测溢出阈值 | `23000` (`8000 + 15000`) / `tok > 225000` |
| `MaxToolOutput` / `MaxReadLines` | `30000` bytes / `2000` lines |
| `fixedOverhead`（日志 `run.start` 实测） | `1331` tokens（所有 `#60`–`#64` 与 `#56` 均为 `1331`） |

---

## 2. 只读输入与 SHA-256 校验

| 文件 | SHA-256 | 说明 |
|---|---|---|
| `baseline-dataset/db/agent.sqlite3` | `f883a4441957c802dd9bb3490c94ba5fc3799d52eee5372b5724687bb7ee6f4b` | 只读打开（`?mode=ro`），原始目录保持只读不改 |
| `baseline-dataset/raw/data/agent.log` | `ff155bd3f6c65a630db8737de46faf96618d59613f7e5b2ccf21d0a36d6cec6b` | 结构化 JSONL 审计日志 |
| `internal/compaction/compaction.go` | `fe1a2d5da24f52d96f3c4eeda1f4b3b502dad86af6ff717331067c8d4664999b` | 真实压缩逻辑 |
| `internal/store/store.go` | `ed52703515ed9eb96f1369931b8f3be558bf313607eba1e99a59c5b6b0d2e3d1` | SQLite 存储实现 |

---

## 3. SQLite Schema 与字段覆盖审计

### 3.1 表结构（`internal/store/store.go` 与基线库一致）
- `sessions`: `id INTEGER PRIMARY KEY AUTOINCREMENT`, `title TEXT`, `created_at TEXT`
- `messages`: `id INTEGER PRIMARY KEY AUTOINCREMENT`, `session_id INTEGER NOT NULL REFERENCES sessions(id)`, `role TEXT`, `content TEXT`, `tool_calls TEXT`, `tool_call_id TEXT`, `name TEXT`, `created_at TEXT`
- 索引：`idx_messages_session_id ON messages(session_id, id)`
- **存储契约差异提示**：`store.LoadMessages(sessionID)` 当前仅查询 `role, content, tool_calls, tool_call_id, name`，**未返回 `messages.id` 与 `created_at`**。后续索引化若复用真实消息 ID 与时间戳，需要最小扩展或只在只读读取路径投影，生产写入无需破坏既有表结构。

### 3.2 `#60`–`#64` 持久化消息覆盖统计

| Session | 总条数 | Role 明细 | `content` 原始字节 | 非 UTF-8 `content` 行 | `tool_calls` 非空 | `tool_call_id` / `name` 非空 | `created_at` 覆盖 | 孤儿/悬空/重名 ID | 时间范围 (库内 localtime) |
|---:|---:|---|---:|---:|---:|---:|---:|---:|---|
| `#60` | 1,084 | `user:3, assistant:524, tool:557` | 735,012 | 7 | 523 | 557 / 557 | 1,084 | 0 / 0 / 0 | `2026-12-09 03:19:02` .. `05:45:33` |
| `#61` | 629 | `user:2, assistant:311, tool:316` | 611,139 | 6 | 311 | 316 / 316 | 629 | 0 / 0 / 0 | `2026-12-09 03:48:27` .. `04:45:44` |
| `#62` | 367 | `user:2, assistant:183, tool:182` | 317,579 | 1 | 182 | 182 / 182 | 367 | 0 / 0 / 0 | `2026-12-09 03:48:31` .. `04:33:43` |
| `#63` | 212 | `user:1, assistant:84, tool:127` | 170,642 | 2 | 84 | 127 / 127 | 212 | 0 / 0 / 0 | `2026-12-09 04:53:52` .. `05:19:09` |
| `#64` | 153 | `user:1, assistant:56, tool:96` | 209,383 | 2 | 56 | 96 / 96 | 153 | 0 / 0 / 0 | `2026-12-09 04:58:27` .. `05:24:24` |
| **合计** | **2,445** | `user:9, assistant:1158, tool:1278` | **2,043,755** | **18** | **1,156** | **1,278 / 1,278** | **2,445** | **0 / 0 / 0** | — |

注：全库 62 个会话中共有 `45` 条 `content` 含非 UTF-8 原始字节（`role/tool_calls/tool_call_id/name/created_at` 非 UTF-8 为 `0`）。

### 3.3 全库 AutoCompact / Reactive 事件盘点
- `#60`–`#64` 中 **0 次** AutoCompact，**0 次** Reactive。
- 仅历史会话 **`#56`**（共 1,689 条消息）存在 1 次真实持久化 AutoCompact 记录：
  - DB `id=6236`: `[compact-boundary trigger=auto pre_tokens=227036 summarized=1463 keep=8]`
  - DB `id=6237`: 延续摘要（`14,513` 字节）
  - 日志：`compact.auto_start` / `compact.auto_done`（`summary_bytes=15468, duration_ms=39361`）及 15 次 `compact.micro`。可用于后续 `recorded` 摘要参考核对，但**不代表 `#60`–`#64` 自然触发分布**。

### 3.4 日志指标覆盖与已知数据限制

| Session | `llm.request_done` | `run.iter_llm_done` | `sum_prompt_tokens` | `compact.micro` | 终止/截断说明 |
|---:|---:|---:|---:|---:|---|
| `#60` | 524 | 524 | 56,561,164 | 13 | Run1/2 达 `run.max_iterations(256)`，Run3 正常 `run.finish` |
| `#61` | 312 | 312 | 23,747,626 | 11 | Run1 超时于 `chat` (`iters=137`)；Run2 于 `iter=176` 执行工具期 `run.canceled`（该次 assistant 未入库） |
| `#62` | 184 | 184 | 13,146,777 | 6 | Run1 于 `iter=142` 执行工具期 `run.canceled`（该次 assistant 未入库）；Run2 正常 `run.finish(42)` |
| `#63` | 85 | 85 | 5,828,946 | 2 | Run1 于 `iter=85` 执行工具期 `run.canceled`（该次 assistant 未入库） |
| `#64` | 57 | 57 | 2,887,527 | 2 | Run1 于 `iter=57` 执行工具期 `run.canceled`（该次 assistant 未入库） |

**已知限制（必须在后续 X1–X5 报告中明示）**：
1. **无逐请求 API 快照**：SQLite 仅保存持久化消息；模型单轮实际看到的 `MicroCompact` 后上下文需按 `Run()` 边界与 `Pre()` 规则回放重建。
2. **字段缺失**：数据库与日志均**未保存** `completion_tokens`、`cached_tokens`、`reasoning` 字段、独立 `exit_code`、以及 S2 图像二进制（仅基线 `#60`–`#64` 处于 S2 之前，无图像消息）。
3. **工具入库前截断**：`#60`–`#64` 中已存在被工具层截断至 ~30KB 的输出（例如 `#60` `id=6456/8358`、`#61` `id=6908/7334`、`#62` `id=7468`、`#63` `id=8210`、`#64` `id=8572/8860`，含 `... [N 字符已截断，完整结果可分段重取] ...`）。任何离线恢复均只能恢复已入库的截断后正文，不得宣称恢复了被截断前的全部进程输出。
4. **原始 BLOB 编码**：`#60`–`#64` 共有 `18` 条 `tool` 消息含非 UTF-8 原始字节，Go 侧通过 `CAST(content AS BLOB)` 可无损读取原始字节，而 Python 默认 UTF-8 解码会抛异常。

---

## 4. E0 自然回放验证（`experiments/s3-indexed-compaction/e0_replay_test.go`）

运行命令：`go test ./experiments/s3-indexed-compaction/...`（`TestX0_E0NaturalReplay`，PASS）。

按《实验方案》§4.1 区分两种计数口径对 `#60`–`#64` 执行 E0 自然回放（`fixedOverhead = 1331`，每个 `role=user` 视为一次 `Run()` 重载边界）：

| Session | 日志 `compact.micro` | 口径 A：`anchor + logged_ptok` | 口径 A 偏差 | 口径 B：`estimated` (`inputTokens=0`) | 说明 |
|---|---:|---:|---|---:|---|
| `#60` | **13** | **13** (`auto=0`) | **0（13/13 完全逐字段一致）** | 12 (`auto=0`) | `tokens_before/after/saved_est/cleared/urgent` 全部精确匹配 |
| `#61` | **11** | **11** (`auto=0`) | **0（11/11 完全逐字段一致）** | 8 (`auto=0`) | 按 Run 切分对齐 `run.iter_llm_done` 后 11/11 精确匹配 |
| `#62` | **6** | **6** (`auto=0`) | **0（6/6 完全逐字段一致）** | 5 (`auto=0`) | Run1 末轮 `run.canceled` 未入库，按 Run 对齐后 6/6 精确匹配 |
| `#63` | **2** | **2** (`auto=0`) | **0（2/2 完全逐字段一致）** | 1 (`auto=0`) | 2/2 精确匹配 |
| `#64` | **2** | **2** (`auto=0`) | **0（2/2 完全逐字段一致）** | 1 (`auto=0`) | 2/2 精确匹配 |
| **合计** | **34** | **34** (`auto=0`) | **34/34 比特级一致** | **27** (`auto=0`) | — |

**X0 关键方法学结论**：
1. 现有 `compaction.Compactor` + `Agent.Run` 的 `tokenAnchor` + `Run()` 重载语义在口径 A 下可 **34/34 比特级复现**基线 V0 的全部 `compact.micro` 触发位置与释放量，证明回放重建引擎与基线数据完全对齐。
2. 口径 B（纯 `EstimateTokens()*4/3 + 1331`）共触发 `27` 次而非 `34` 次，原因在于当前内置启发式估算相对 `deepseek-flash` 真实 `prompt_tokens` 存在低估（例如 `#60` Run2 末轮锚点实测 `195,241`，纯估算仅 `132,309`）。因此后续 X2–X4 对比实验在计算自然触发与候选压缩视图估算 Token 时，必须严格区分 `anchor+logged_ptok`（仅适用于 E0 基线轨迹）与 `estimated`（统一估算口径），不得混淆。
