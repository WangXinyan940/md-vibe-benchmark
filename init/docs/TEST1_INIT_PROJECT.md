# 项目初始化设计

## 项目目标

创建一个基于OpenMM的，能够使用固定流程的简化脚本，读取Amber param7格式的输入，进行分子动力学模拟的工具箱。

## 要求

本项目负责提供分子模拟所需的函数工具，封装能量最小化、NVT、NPT等过程。同时，项目也需要一个命令行工具，可以基于输入的`.inpcrd`和`.prmtop`文件，单独运行能量最小化、NVT、NPT等步骤，并通过MDAnalysis的selection工具实现对原子group的选中与限制势的添加。
模拟过程中，温度、压强，都是需要暴露的参数。具体调用方式参考amber和gromacs的命令行工具，允许创建toml格式的配置文件。
项目需要使用pyproject.toml安装，且用mypy和ruff进行格式化与类型检查。

## 注意事项

OpenMM在异构计算的进程初始化上存在一些设计问题，需要使用multiprocessing，开启一个子进程后，在子进程中创建openmm.Context，才能保证每个步骤的Contexxt不会互相影响。
另外，在Linux平台下需要用fork创建子进程，在MacOS和Windows下只能用Spawn。

除标准库外，本项目仅可依赖如下仓库：
- OpenMM
- Parmed
- MDAnalysis
- ruff
- mypy

## 测试

项目需要对基础功能进行测试，要求基于给定输入文件，测试如下流程：
- 能量最小化
- 能量最小化 + NVT + NPT
- 能量最小化 + restrained NVT + restrained NPT + production NPT

每个测试都使用Reference Platform和OpenCL Platform，测试时的模拟步数可以尽量小，测试通过性即可。

测试文件存储在`docs/data/`中，名称为`ala5_ace_nme_solv.inpcrd`和`ala5_ace_nme_solv.prmtop`。

## 开发环境

项目开发使用pixi管理环境。如果发现找不到环境，可以在项目根目录使用`pixi run {command}`。

## 示例

假设我们在`init/`目录中拥有`init.inpcrd`和`init.prmtop`两个文件。

### Step 1. 能量最小化

我们计划将能量最小化步骤存在`01_opt/`目录中，这样就需要创建toml文件：
```toml
[ general ]
type = minimization
step = 10000 # max iteration = 10000

[ minimization ]
energy_tolerance = 1.0 # 1.0 kcal/mol

[ restraint ]
selection = "protein"
force_constant = 100.0 # 100.0 kcal/mol/nm^2

[ output ]
state = em.xml
log = em.log
log_interval = 1000
```

在bash中运行如下命令（假定我们的工具叫mdtoolkit，缩写mdtk）：
```bash
mdtk -i init/init.inpcrd -p init/init.prmtop -c opt.toml -o 01_opt/ -r init/init.inpcrd --platform opencl
```

### Step 2. Restrained 150 K NVT模拟

toml文件为：
```toml
[ general ]
type = nvt
step = 10000 # max iteration = 10000
timestep = 0.001 # 0.001 ps = 1.0 fs

[ thermostat ] # 固定使用Langevin middle thermostat
temperature = 150.0 # 150 K
coupling = 1.0 # 1.0 / ps

[ restraint ]
selection = "protein"
force_constant = 100.0 # 100.0 kcal/mol/nm^2

[ output ]
state = nvt-150.xml
trajectory = nvt-150.dcd
trajectory_interval = 1000
log = nvt-150.log
log_interval = 1000
```

在bash中运行如下命令：
```bash
mdtk -i 01_opt/em.xml -p init/init.prmtop -c nvt-150.toml  -o 02_nvt-150/ -r 01_opt/em.xml --platform opencl
```

### Step 3. Restrained 300 K NPT模拟

toml文件为：
```toml
[ general ]
type = npt
step = 10000 # max iteration = 10000
timestep = 0.002 # 0.002 ps = 2.0 fs

[ thermostat ] # 固定使用Langevin middle thermostat
temperature = 300.0 # 150 K
coupling = 1.0 # 1.0 / ps

[ barostat ]
pressure = 1.0 # 1.0 atm

[ restraint ]
selection = "protein"
force_constant = 50.0 # 50.0 kcal/mol/nm^2

[ output ]
state = npt-300.xml
trajectory = npt-300.dcd
trajectory_interval = 1000
log = npt-300.log
log_interval = 1000
```

在bash中运行如下命令：
```bash
mdtk -i 02_nvt-150/em.xml -p init/init.prmtop -c npt-300.toml  -o 03_npt-300/ -r 02_nvt-150/nvt-150.xml --platform opencl
```

### Step 4. Free NPT production

toml文件为：
```toml
[ general ]
type = npt
step = 10000 # max iteration = 10000
timestep = 0.002 # 0.002 ps = 2.0 fs

[ thermostat ] # 固定使用Langevin middle thermostat
temperature = 300.0 # 150 K
coupling = 1.0 # 1.0 / ps

[ barostat ]
pressure = 1.0 # 1.0 atm


[ output ]
state = npt-prod.xml
trajectory = npt-prod.dcd
trajectory_interval = 1000
log = npt-prod.log
log_interval = 1000
```

在bash中运行如下命令：
```bash
mdtk -i 03_npt-300/npt-300.xml -p init/init.prmtop -c npt-prod.toml  -o 04_npt-prod/ --platform opencl
```
