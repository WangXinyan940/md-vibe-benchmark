# 项目计划：mdtoolkit — OpenMM 分子动力学工具箱

## Context

根据 `docs/TEST1_INIT_PROJECT.md`，本项目需要构建一个名为 `mdtoolkit` 的 Python 包，提供：

1. 封装 OpenMM 能量最小化、NVT、NPT 流程的函数工具
2. 命令行工具 `mdtk`，读取 Amber `.inpcrd`/`.prmtop` 及 TOML 配置文件，依次执行各模拟步骤
3. 通过 MDAnalysis selection 语法选择原子组并添加约束势
4. 利用 `multiprocessing` 将每个步骤隔离到子进程，避免 OpenMM Context 互相干扰

---

## 目标文件结构

```
src/
└── mdtoolkit/
    ├── __init__.py       # 包版本声明
    ├── config.py         # TOML 配置解析（dataclasses）
    ├── restraints.py     # MDAnalysis 选择 + OpenMM 约束力
    ├── simulation.py     # 核心模拟逻辑（在子进程内执行）
    ├── runner.py         # multiprocessing 子进程编排
    └── cli.py            # argparse CLI 入口（mdtk 命令）
tests/
└── test_simulation.py    # pytest 测试（3 条工作流 × 2 平台）
```

---

## 模块设计

### `config.py` — TOML 配置解析

使用 Python 3.11+ 内置 `tomllib` 解析 TOML，映射到 dataclasses：

```python
@dataclass
class GeneralConfig:
    type: str           # "minimization" | "nvt" | "npt"
    step: int
    timestep: float = 0.002  # ps，仅 nvt/npt 使用

@dataclass
class MinimizationConfig:
    energy_tolerance: float = 10.0  # kJ/mol

@dataclass
class ThermostatConfig:
    temperature: float   # K
    coupling: float = 1.0  # ps^-1，Langevin friction

@dataclass
class BarostatConfig:
    pressure: float = 1.0  # atm

@dataclass
class RestraintConfig:
    selection: str        # MDAnalysis selection string
    force_constant: float # kcal/mol/Å^2，需转换为 OpenMM 单位

@dataclass
class OutputConfig:
    state: str | None = None
    trajectory: str | None = None
    trajectory_interval: int = 1000
    log: str | None = None
    log_interval: int = 1000

@dataclass
class SimulationConfig:
    general: GeneralConfig
    minimization: MinimizationConfig | None
    thermostat: ThermostatConfig | None
    barostat: BarostatConfig | None
    restraint: RestraintConfig | None
    output: OutputConfig
```

对外暴露函数：`load_config(path: Path) -> SimulationConfig`

---

### `restraints.py` — MDAnalysis 选择 + 约束力

```python
def build_restraint_force(
    topology_path: Path,
    reference_path: Path,   # .inpcrd 或 .xml
    selection: str,
    force_constant: float,  # kcal/mol/Å^2
) -> openmm.CustomExternalForce:
    ...
```

实现要点：
- 用 MDAnalysis 加载拓扑和参考坐标，执行 `u.select_atoms(selection)` 获取原子索引
- 创建 `openmm.CustomExternalForce("k*((x-x0)^2+(y-y0)^2+(z-z0)^2)")`
- 力常数单位转换：kcal/mol/Å² × 4.184 × 100 = kJ/mol/nm²
- 为每个选中原子添加全局参数及参考位置

---

### `simulation.py` — 核心模拟函数

所有函数接收 `dict` 参数，在子进程内执行。**OpenMM import 在函数体内部**，确保进程隔离：

```python
def run_minimization(args: dict) -> None:
    import openmm, openmm.app, openmm.unit, parmed
    # 1. 加载拓扑（parmed）
    # 2. 创建系统（createSystem）
    # 3. 可选：添加约束力（restraints）
    # 4. 创建 VerletIntegrator（仅用于建立 Context）
    # 5. 创建 Context + 设置位置
    # 6. minimizeEnergy(tolerance, maxIterations)
    # 7. 保存状态 XML

def run_nvt(args: dict) -> None:
    # 同上，使用 LangevinMiddleIntegrator
    # 添加 DCD reporter 和 log reporter
    # simulation.step(n_steps)

def run_npt(args: dict) -> None:
    # 同 NVT，额外添加 MonteCarloBarostat
```

**输入加载规则：**
- `.inpcrd` / `.rst7` → `parmed.load_file` + `AmberInpcrdFile` 读取坐标
- `.xml` → `XmlSerializer.deserializeState` 恢复完整状态（坐标 + 速度 + 盒子）

---

### `runner.py` — multiprocessing 子进程编排

```python
def simulation_step(target_fn_name: str, args: dict) -> None:
    ctx = multiprocessing.get_context("fork")
    p = ctx.Process(target=_worker, args=(target_fn_name, args))
    p.start()
    p.join()
    if p.exitcode != 0:
        raise RuntimeError(f"Simulation step failed (exit code {p.exitcode})")
```

`_worker` 在子进程内 import `mdtoolkit.simulation` 并调用对应函数，保证每次 OpenMM Platform 初始化都在独立进程中，避免 GPU 上下文冲突。

---

### `cli.py` — 命令行入口

```python
def main() -> None:
    parser = argparse.ArgumentParser(prog="mdtk")
    parser.add_argument("-i", "--input",      required=True)  # .inpcrd 或 .xml（输入坐标/状态）
    parser.add_argument("-p", "--topology",   required=True)  # .prmtop
    parser.add_argument("-c", "--config",     required=True)  # TOML 配置文件
    parser.add_argument("-o", "--output",     required=True)  # 输出目录
    parser.add_argument("-r", "--reference",  default=None)   # 约束参考坐标
    parser.add_argument("--platform",         default="reference")  # OpenMM platform
```

**主流程：**
1. 解析参数，创建输出目录
2. 用 `load_config()` 解析 TOML
3. 根据 `config.general.type` 调用 `runner.simulation_step(...)`

---

## TOML 配置格式参考

### 能量最小化

```toml
[general]
type = "minimization"
step = 10000

[minimization]
energy_tolerance = 1.0   # kJ/mol

[restraint]              # 可选
selection = "protein"
force_constant = 100.0   # kcal/mol/Å^2

[output]
state = "em.xml"
log = "em.log"
log_interval = 1000
```

### NVT（含约束）

```toml
[general]
type = "nvt"
step = 10000
timestep = 0.001         # ps

[thermostat]             # 固定使用 Langevin middle thermostat
temperature = 150.0      # K
coupling = 1.0           # ps^-1

[restraint]
selection = "protein"
force_constant = 100.0

[output]
state = "nvt-150.xml"
trajectory = "nvt-150.dcd"
trajectory_interval = 1000
log = "nvt-150.log"
log_interval = 1000
```

### NPT（含约束）

```toml
[general]
type = "npt"
step = 10000
timestep = 0.002         # ps

[thermostat]
temperature = 300.0
coupling = 1.0

[barostat]
pressure = 1.0           # atm

[restraint]
selection = "protein"
force_constant = 50.0

[output]
state = "npt-300.xml"
trajectory = "npt-300.dcd"
trajectory_interval = 1000
log = "npt-300.log"
log_interval = 1000
```

### Free NPT production（无约束）

```toml
[general]
type = "npt"
step = 10000
timestep = 0.002

[thermostat]
temperature = 300.0
coupling = 1.0

[barostat]
pressure = 1.0

[output]
state = "npt-prod.xml"
trajectory = "npt-prod.dcd"
trajectory_interval = 1000
log = "npt-prod.log"
log_interval = 1000
```

---

## 典型 CLI 调用顺序

```bash
# Step 1: 能量最小化
mdtk -i init/init.inpcrd -p init/init.prmtop \
     -c 01_opt/opt.toml -o 01_opt/ \
     -r init/init.inpcrd --platform opencl

# Step 2: Restrained NVT @ 150K
mdtk -i 01_opt/em.xml -p init/init.prmtop \
     -c 02_nvt-150/nvt-150.toml -o 02_nvt-150/ \
     -r 01_opt/em.xml --platform opencl

# Step 3: Restrained NPT @ 300K
mdtk -i 02_nvt-150/nvt-150.xml -p init/init.prmtop \
     -c 03_npt-300/npt-300.toml -o 03_npt-300/ \
     -r 02_nvt-150/nvt-150.xml --platform opencl

# Step 4: Free NPT production
mdtk -i 03_npt-300/npt-300.xml -p init/init.prmtop \
     -c 04_npt-prod/npt-prod.toml -o 04_npt-prod/ --platform opencl
```

---

## 测试设计

**文件：** `tests/test_simulation.py`
**测试输入：** `docs/data/ala5_ace_nme_solv.inpcrd` + `docs/data/ala5_ace_nme_solv.prmtop`

```python
@pytest.mark.parametrize("platform", ["reference", "opencl"])
def test_minimization(platform, tmp_path):
    """仅能量最小化"""
    ...

@pytest.mark.parametrize("platform", ["reference", "opencl"])
def test_em_nvt_npt(platform, tmp_path):
    """能量最小化 + NVT + NPT"""
    ...

@pytest.mark.parametrize("platform", ["reference", "opencl"])
def test_restrained_full_workflow(platform, tmp_path):
    """能量最小化(restrained) + NVT(restrained, 150K)
       + NPT(restrained, 300K) + NPT(free, production)"""
    ...
```

每个测试步数尽量小（≤100 步），验证：
- 输出目录存在预期 `.xml` 状态文件
- 日志文件存在且非空

---

## 关键约束

| 约束 | 处理方式 |
|------|---------|
| 仅限 OpenMM / Parmed / MDAnalysis + stdlib | 不引入 numpy 等额外第三方包 |
| multiprocessing 进程隔离 | 每步 `fork` 子进程，OpenMM import 在子进程内 |
| mypy strict 模式 | 所有公共 API 标注类型，避免 `Any` |
| ruff 规则 E/F/I/UP/B/SIM | 代码符合 lint 规则 |
| Python ≥ 3.11 | 使用内置 `tomllib`，支持 `X \| Y` union 语法 |

---

## 实施顺序

1. 创建 `src/mdtoolkit/` 目录及各模块文件
2. 实现 `config.py`（TOML 解析 + dataclasses）
3. 实现 `restraints.py`（MDAnalysis 选择 + CustomExternalForce）
4. 实现 `simulation.py`（最小化、NVT、NPT 核心函数）
5. 实现 `runner.py`（fork 子进程编排）
6. 实现 `cli.py`（argparse 入口）
7. 编写 `tests/test_simulation.py`（3 工作流 × 2 平台）
8. 运行 `ruff check` / `mypy` 确认格式和类型
9. 运行 `pytest` 验证所有测试通过

---

## 验证命令

```bash
# 安装包（开发模式）
pixi run uv pip install -e .

# 类型检查
pixi run mypy src/mdtoolkit/

# 代码格式检查
pixi run ruff check src/ tests/

# 运行测试
pixi run pytest tests/ -v
```
