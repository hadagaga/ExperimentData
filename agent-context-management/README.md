# Agent 上下文管理：S3 索引化压缩实验材料

对应文章：[《关于实际问题解答中，Agent 上下文管理和设计的一些思考》](https://hada.asia/2026/12/10/关于实际问题解答中，Agent上下文管理和设计的一些思考/)

本目录只包含文章引用的报告、聚合明细与控制清单；逐条轨迹与实验代码不在其中。

---

## 1. 文件与正文的对应关系

| 文件 | 内容 | 对应正文 |
|---|---|---|
| `s3-indexed-compaction/REPORT.md` | E0–E3 四组离线对照：9 个切点的容量、14 条探针的固定检索、检索后的上下文再膨胀、`#56` 真实摘要对照 | 「第一轮实验：索引化压缩是否可行？」；图 7 |
| `s3-indexed-compaction/BEHAVIOR_EVAL_REPORT.md` | B1：4 个场景 × 2 方案的 8 次在线对照 | 「第二轮实验：Agent 是否能够有效地恢复历史信息？」；图 8 |
| `s3-indexed-compaction/behavior_b2_b3/REPORT.md` | B2（Micro 共享索引，21 次运行）、B3（`e3a` vs `e3b`，24 次运行 + 12 次摘要请求）、B4（引用复用离线回归与在线验收） | 「第三轮实验：共享索引与语义摘要」；图 9 / 图 10 / 图 12 |
| `s3-indexed-compaction/behavior_b2_b3/metrics.csv` | 上述 45 次在线运行的逐次用量（prompt / cached / completion / 耗时 / 工具次数 / 事实命中） | 第三轮实验各汇总表的原始行 |
| `s3-indexed-compaction/WATERMARK_REPORT.md` | I6：五个会话 × 6 档触发水位 × 2 种负载的零 API 全轨迹回放（110 组） | 「是否可以更早地触发 AutoCompact？」；图 13 |
| `s3-indexed-compaction/MANIFEST.md` | 冻结输入、字段覆盖审计、E0 自然回放的 34/34 复现过程 | 第一轮实验的方法学前提 |
| `s3-indexed-compaction/behavior_b2_b3/MANIFEST.md` | B2/B3/B4 的控制变量：模型与窗口、工具预算、超时、随机与交错顺序、对照组定义 | 第三轮实验的方法学前提 |
| `s3-indexed-compaction/metrics.csv` | 离线逐用例明细（强制压缩与固定探针的逐条结果） | 第一轮实验的原始行 |
| `s3-indexed-compaction/watermark_metrics.csv` | 水位回放逐会话逐变体明细 | 图 13 的原始行 |
| `s3-indexed-compaction/i5_probe_results.csv`、`i5_prod_metrics.csv` | 生产工具链下 17 条探针的检索结果与压缩前后体积 | §2.2 检索对照 |
| `s3-indexed-compaction/probes_summary.md` | 17 条冻结探针的设计（类别 / 切点 / 检索方式 / 证据类型） | §2.2 |
| `s3-indexed-compaction/behavior_b2_b3/b4_online_result.md` | 跨压缩周期的引用复用在线验收（数值字段 + 问答摘录） | 「B4：再次折叠是否应该产生新的归档？」 |

## 2. 阅读前请注意的口径

1. **离线与在线不能合并**：离线部分是固定历史轨迹回放，Token 为本地估算（`estimated` 口径）；在线部分是真实 API 调用。报告里 34 次 Micro（`anchor+logged_ptok` 口径）与 27 次（`estimated` 口径）是两套统计，不可混用，也不可与水位回放的触发次数比较。
2. **摘要替身不等于摘要质量**：E0/E1 使用固定长度 `stub`，E3 的工作状态由确定性模板生成，所以离线体积对比只说明机制与体积，不说明语义摘要的优劣。
3. **B1 的加总有一处已更正的笔误**：该文件 §3 初版写作 51 次（77.3%），按 §1 明细逐行为 53 次（80.3%）。本包已直接采用更正值并加编者注，核对过程见 `behavior_b2_b3/REPORT.md` §1.2。
4. **Token 差异不等于费用差异**：运行环境未提供账单单价，`total_cost` 留空；`cached` 与 `uncached` 需分开看。
5. **样本量有限**：B1 每个格子 1 次；B2 除个别场景 3 次外多为 1 次；B3 每格 3 次。这些数据支持「机制工程可行、具备实际工作价值」，不支持「完整长程任务成功率提升」。
6. **本包内无法复现**：报告中的会话编号在本包内无对应记录，`REPORT.md` 里引用的测试函数与实验代码也未随包发布；若需要复算，需要原始数据集。

## 3. 尚未验证的部分

- 真实隔离容器环境下的端到端长程 A/B（完整任务成功率、总费用、KV Cache 命中率）；
- 低水位（64K / 96K / 128K）在真实运行中的触发频率与成本；
- 自然触发下 Agent 自主走「归档—检索—展开」链路的比例（现有 B1/B2 的部分场景由程序强制或引导触发）。

---

如需引用本目录数据，请注明出处与实验口径；报告中的结论边界以各文件末尾的「限制」小节为准。
