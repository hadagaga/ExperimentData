# B4 在线联合验收（跨压缩周期原文恢复与引用复用）

> 原始结果文件为实验程序落盘的 `b4_online_result.json`（未随包发布）。本文件保留全部数值字段，回答正文仅作标识脱敏与截断。

## 1. 运行条件

- 场景：`M-C1`（`#60[300]`），`e3a` 模式，代码提交 `0e680c3`
- 流程：`MicroCompact`（cleared=61）→ 检索 `history/index.jsonl` 并 `read_file` 完整读取 → 中间收口轮 → **强制** `AutoCompact(KeepRecent=2)` → 第二轮在线回查
- 提示：本场景由实验程序显式引导读取历史并强制触发 AutoCompact，验证的是**机制协作**，不是自然触发下的自主行为

## 2. 结果字段

| 字段 | 值 |
|---|---|
| `forced_compaction` | `true` |
| `archive_bytes` | `363,803` |
| `index_bytes` | `212,743` |
| `export_count` | `323` |
| `turn1_reads` | `1` |
| `turn1_facts` | `1/1`（目标标识命中） |
| `reused_in_index` | `1`（`seq 324` 的读取结果被登记为复用引用） |
| `reused_check_ref` | `history/messages/000324.txt` |
| `dup_read_files` | `0`（磁盘上未产生重复正文） |
| `turn2_facts` | `1/1`（跨周期回查命中，两个入口均可读） |

## 3. 两轮回答摘要（脱敏）

**Turn 1**：模型通过 `history/index.jsonl` 定位到唯一记录目标表格的那条工具结果，用 `read_file` 完整读取 `history/messages/000013.txt`（103 行），并从正文表格中给出精确标识符 `<ground-id-A>` 及其名称与题量。

**Turn 2**：模型重新解析 `history/index.jsonl` 并直接读取源文件（明确声明不依赖记忆），确认 `history/messages/000013.txt` 在索引中存在两处记录——`seq 13`（原始导出，`call_preview` 指向源文件）与 `seq 324`（本轮复用引用）；两处均完整可读，回答命中。

## 4. 结论边界

- 验证的是：MicroCompact 归档 → Read 展开 → AutoCompact 复用同一根引用 → 跨周期再次恢复，这条链路上**正文不重复导出、引用可追溯**。
- 未验证：自然触发条件下 Agent 是否主动走这条链路；也未覆盖长程任务中的连续多轮归档。
