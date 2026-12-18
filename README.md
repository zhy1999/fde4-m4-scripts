# M4 运行脚本模板（4 组）

## 文件
- run_task.sh           单次任务：参数检查 → 调用 mc_pi → 保存参数/输出/日志/退出码/端到端耗时 → 判定 task_status
- run_baseline_s04.sh   S04 基线：预热 1 次（seed 0，不计）+ 种子 1..5 各 1 次 → 输出 RMSE、端到端中位数/范围

## 快速开始
    cd ~/private_data/FDE
    make                      # 编译 B0: gcc -O2 -Wall -Wextra mc_pi.c -o mc_pi -lm
    cp run_task.sh run_baseline_s04.sh .
    chmod +x run_task.sh run_baseline_s04.sh

    # 单次（-n 或 -d 二选一）
    ./run_task.sh -n 100000000 -s 1 -o runs
    ./run_task.sh -d 4 -s 1 -o runs

    # S04 4 位档基线（预热+5 种子+RMSE+中位数）
    ./run_baseline_s04.sh -d 4 -o runs

## 输出约定（每次 run 一个目录，不覆盖）
    runs/<UTC时间>_n<N>_s<S>/
      cmd.txt params.txt binary.md5
      stdout.txt stderr.txt exit_code e2e_sec.txt task_status

task_status: OK | FAIL_PROGRAM（退出码非 0）| FAIL_OUTPUT（缺 pi/samples/time_sec 字段）
退出码: 0 成功 / 2 参数错误 / 3 环境错误 / 10 程序报错 / 11 输出不符合约定

## 说明
- -d 的采样量由程序内部换算（N≈(1.642/(0.5*10^-d))^2）：d4≈1.08e9，d5≈1.08e11，d6≈1.08e13；正式配额/超时按助教说明。
- 每次运行保存原始记录；复跑请用新输出目录或直接复用脚本（会自动建新目录）。

## Python 版与汇总
- run_task.py        与 run_task.sh 等价（Python 3，无第三方依赖）
- summarize_s04.py   扫描 runs 目录→按 版本(label)/精度档 汇总 RMSE、有效次数、e2e 中位数与范围，并按 S04 上限自动判定 达标/未达标/未完成
- -l / --label 给版本打标（B0/B1/D0/D1），汇总时按 label 分组

### 用法
    ./run_task.py -d 4 -s 1 -o runs -l B0
    ./run_baseline_s04.sh -d 4 -o runs -l B0     # 预热+5 种子
    python3 summarize_s04.py runs --digits 4

### 汇总输出示例
    版本   位数  有效  RMSE      上限      判定   e2e中位数(s)  范围(s)
    B0    4    5     1.25e-03  5.0e-05   未达标  0.0082       [0.0078, 0.0118]
