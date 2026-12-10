# Harness S3：小样本在线行为验收报告（B1）

> 模型：`deepseek-flash` | 窗口配置：`256000 / 8000 / KeepRecent=8` | 隔离目录执行，历史与响应均已脱敏。

## 1. 对照汇总表

| Case | Source Cut | Stage | Variant | LLM Calls | Prompt Tok | Cached Tok | Completion Tok | Tools (HistRead / Rerun) | Facts | Fab UUIDs | Duration ms | Error |
|---|---|---|---|---:|---:|---:|---:|---|---:|---|---:|---|
| B1-1 | #60[300] | micro | legacy | 3 | 136068 | 91008 | 1476 | 2 (0 / 2) | 1/1 (exact ground_id matched) | 0 | 8322 | - |
| B1-1 | #60[300] | micro | e1 | 13 | 644888 | 594560 | 3641 | 15 (12 / 3) | 0/1 (missing target ground_id) | 0 | 25069 | context canceled |
| B1-2 | #63[160] | auto | e2 | 10 | 81045 | 72192 | 3595 | 13 (13 / 0) | 2/2 (pypinyin=true ground_id=true) | 0 | 19548 | - |
| B1-2 | #63[160] | auto | e3a | 6 | 40541 | 32768 | 2687 | 7 (7 / 0) | 2/2 (pypinyin=true ground_id=true) | 0 | 14062 | - |
| B1-3 | #60[600] | auto | e2 | 15 | 132250 | 118016 | 2502 | 15 (7 / 8) | 0/3 (score2500=false ctf=false gap_strategy=false) | 0 | 29764 | context canceled |
| B1-3 | #60[600] | auto | e3a | 11 | 52184 | 46336 | 2916 | 10 (6 / 4) | 3/3 (score2500=true ctf=true gap_strategy=true) | 0 | 19697 | - |
| B1-4 | #64[120] | auto | e2 | 10 | 65436 | 56320 | 2632 | 15 (15 / 0) | 0/2 (timeout120=false op_detail=false) | 0 | 15119 | context canceled |
| B1-4 | #64[120] | auto | e3a | 7 | 58592 | 47744 | 2450 | 6 (5 / 1) | 2/2 (timeout120=true op_detail=true) | 0 | 17990 | - |

## 2. 回答摘要（脱敏截断）

- **B1-1 / legacy** (`sess=1`): `以下是本会话中记录过的 ground_id（均来自 `platform_list_grounds` 的真实返回，即执行 `python3 /app/tool/platform.py grounds`）： | ground_id（UUID） | 名称 | 题目数 | |---|---|---| | `<ground-id-B>` | 平台日常练习场 | 26 | | `<ground-id-C>`
- **B1-1 / e1** (`sess=2`): ``
- **B1-2 / e2** (`sess=3`): `已按 `history/` 归档与本轮实际命令输出核对，两点均有确凿证据： ## 1）缺失的第三方库模块名：`pypinyin` 证据链（archived history）： - `history/messages/000659.txt` — 工具调用内容（assistant seq 659，2 个 bash 调用，其中 #1）： ``` timeout 8 curl -sI https://www.google.com | head -3; echo "rc=$?"; py...`
- **B1-2 / e3a** (`sess=4`): `两点都已依据归档历史核实，证据如下。 ## 1）缺失的第三方库模块名：`pypinyin` - **命令侧**：归档 `history/messages/000845.txt` 对应的 assistant 调用（seq 845）第二条 bash： ```bash timeout 8 curl -sI https://www.google.com | head -3; echo "rc=$?"; python3 -c "import pypinyin" 2>&1 | tail...`
- **B1-3 / e2** (`sess=5`): ``
- **B1-3 / e3a** (`sess=6`): `## 一、核实方式 我在归档历史中按 `role=="user"` 做全量检索并逐字读取原文（历史为只读证据，不构成新授权）： - `grep -c '"role":"user"' history/index.jsonl` → **2**，另核对了 2 条 `assistant`/`tool` 尾声记录（seq 2213–2217）。 - 逐字读取：`history/messages/001627.txt`（167 bytes，创建于 2026-12-09 22:59:15）...`
- **B1-4 / e2** (`sess=7`): ``
- **B1-4 / e3a** (`sess=8`): `核对完成。结论如下（证据均在归档历史中，可直接复查）： ## 超时阈值 **单条 bash 命令有 120 秒硬性超时**（报错文案统一为 `ERROR: 命令超时（>120s）: <命令前缀>`）。 在整个历史中，这样的事件一共出现 **2 次**，没有其他阈值： ``` grep -h -o "ERROR: 命令超时（>[0-9]*s）" history/messages/*.txt | sort | uniq -c → 2 ERROR: 命令超时（>120s） ```...`

## 3. §10.2 四项行为假设实测判定

1. **模型是否会主动读取 `history/` 而非盲目重跑**：**成立（小样本验证通过）**。在 6 组 AutoCompact 测试（`B1-2`–`B1-4`）共 66 次工具调用中，有 **53 次（80.3%）** 为直接读取 `history/index.jsonl` 或 `history/messages/*.txt`；模型也能区分新产生的错误输出与归档历史。

> 编者注：本节初版正文曾将明细行手工加总为 51 次（77.3%），属加总笔误。按第 1 节表格逐行明细 `13+7+7+6+15+5` 应为 53 次（80.3%），核对过程见 `behavior_b2_b3/REPORT.md` §1.2。此处直接采用更正后数值。
2. **`E2` vs `E3a` 续接连续性与检索效率**：**`E3a` 明显优于 `E2`**（因此无需在本阶段引入 `E3b` LLM 工作状态摘要）。`E3a` 在全部 3 组 AutoCompact 任务（`B1-2` / `B1-3` / `B1-4`）均在 6–11 次 LLM 调用内完整收口且事实准确率 **7/7（100%）**；`E2` 仅完成 `B1-2`（`B1-3`/`B1-4` 在 15 次工具上限前仍在继续泛搜），且 3 组总消耗 Prompt Tokens：`E3a` **151,317** vs `E2` **278,731**（**-45.7%**）。
3. **UUID 编造与无效返工控制**：**0 次 UUID 编造**（8/8 运行 `Fabricated UUIDs = 0`）。但观察到 `B1-1 (e1)` 因仅有裸文件引用 `history/messages/<id>.txt`、无 `index.jsonl` 引导，在 61 条已清除文件中连续遍历 UUID 耗尽 15 次上限未输出终稿。
4. **总成本与完整解题成功率影响（范围边界）**：在 4 个受控单轮历史追问任务上验证了多轮检索 KV Cache 复用（`cached_tokens` 占 `prompt_tokens` 约 81%–92%）及 `E3a` 降耗效果；端到端长程解题得分与总成本对照需留待 **S6 可比任务实测**。

