# MD Vibe Benchmark

> 大模型 Vibe Coding 能力基准测试：基于 OpenMM 的分子动力学模拟工具实现

本仓库用于评测大模型的从零实现能力。分子动力学模拟的工程实现相对少见，但拥有完整规范文档，适合对比 Vibe Coding 工具在小众领域的泛化结果。

## 项目目标

构建一个基于 OpenMM 的简化分子动力学工具箱 `mdtoolkit`，提供：

- **流程封装**：能量最小化、NVT、NPT
- **命令行工具**：`mdtk`（读取 `.inpcrd` / `.prmtop` + TOML 配置）
- **原子选择**：MDAnalysis selection 语法 + 约束势
- **进程隔离**：`multiprocessing` 子进程创建 OpenMM Context，避免平台冲突

详细设计见 `init/docs/plan/project_plan.md` 与 `init/docs/TEST1_INIT_PROJECT.md`。

## 目标文件结构

```
src/
└── mdtoolkit/
    ├── __init__.py
    ├── config.py
    ├── restraints.py
    ├── simulation.py
    ├── runner.py
    └── cli.py
tests/
└── test_simulation.py
```

## 提示词流程

### Step 1：从零创建项目

测试 Agent 按照 plan 执行的能力。

> 按照 `docs/TEST1_INIT_PROJECT.md` 中的设计，与 `docs/plan/project_plan.md` 中的计划创建项目。

若添加 MCP 支持：

> 按照 `docs/TEST1_INIT_PROJECT.md` 中的设计，与 `docs/plan/project_plan.md` 中的计划创建项目。在使用 OpenMM、MDAnalysis、ParmEd 时，需要使用 MCP 主动查阅文档。

### Step 2：增加简单功能

测试 Agent 按照示例实现新功能的能力。

> 使用 `openmm.MinimizationReporter`，为 minimization 步骤添加 log。项目整体设计见 `docs/TEST1_INIT_PROJECT.md`，项目创建时的计划见 `docs/plan/project_plan.md`。在使用 OpenMM、MDAnalysis、ParmEd 时，需要使用 MCP 主动查阅文档。

### Step 3：增加复杂功能

测试 Coding Agent 的 Plan+Build 模式。

> 基于现有流程，使用 multiprocessing 和 shared memory 实现 Hamiltonian replica exchange 算法，并基于这一框架实现 Parallel Tempering。在使用 OpenMM、MDAnalysis、ParmEd 时，需要使用 MCP 主动查阅文档。

## 测试与验证

`example/` 中设计了验证任务，正常完成可证明实现的正确性。

## 约束与依赖

- 仅允许使用 OpenMM、ParmEd、MDAnalysis 与标准库
- multiprocessing 子进程隔离 OpenMM Context
- Python >= 3.11（使用内置 `tomllib`）
- ruff / mypy 强制风格与类型约束

## Step 1 测试结果

| Agent 配置 | 结果 | 备注 |
|-----------|------|------|
| Claude Code + Claude Sonnet | ✅ 成功 | 无人工干涉，正常创建项目，能跑 |
| OpenCode + GPT5.2-codex | ⚠️ 需人工干预 | 没搞明白 fork/spawn 对 OpenCL platform 的影响，用 skip test 解决问题；不调 lsp，没能用 TODO |
| OpenCode + GPT5.2-codex + docs MCP | ✅ 成功 | 无人工干涉，正常创建项目，能跑 |
| OpenCode + Qwen3.5 Plus | ❌ 失败 | 项目失败，无修 bug 能力；积极调用 lsp/todo，但不熟悉 pixi 虚拟环境 |
| OpenCode + Qwen3.5 Plus + docs MCP | ❌ 失败 | Unittest 全过，测试案例 blow up（Å/nm 单位混淆）；cli 大小写问题 |
| OpenCode + GLM-5 | ⚠️ 部分成功 | MDAnalysis 读 amber 格式失败，强行创建 pdb；成功解决 Platform 问题但大小写敏感；token 消耗极多 |
| OpenCode + GLM-5 + docs MCP | ✅ 成功 | Unittest 全过，测试案例全过；cli 大小写问题未解决 |
| OpenCode + MiniMax | ❌ 失败 | 实现完成但 unittest 失败（Particle position is NaN）；Å/nm 单位混淆 |
| OpenCode + MiniMax + docs MCP | ❌ 失败 | 包名称和 API 调用混乱 |
