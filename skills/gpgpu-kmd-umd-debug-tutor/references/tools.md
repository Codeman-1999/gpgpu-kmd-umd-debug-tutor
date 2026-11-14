# 工具选择与探针纪律

根据当前缺失证据选工具，不按 star 排名决定适配性。先检查现场可用版本、权限、符号、内核配置和设备后端。用户要求最新能力、具体项目评估或 GitHub 热度时，查询当前官方文档/源码，注明版本或 commit、查询日期；不要沿用参考对话里的 star 和实验性状态作为最新事实。

## 三种容易混淆的概念

| 能力 | 作用域与适用位置 | 关键边界 |
|---|---|---|
| bpftrace | 常规 Linux 路径用 uprobe/uretprobe 观察 API/UMD，tracepoint/kprobe/kretprobe 观察 KMD，快速验证参数、返回、耗时与调用栈 | 探针逻辑通常在内核执行；不是 GPU 指令观测器；需可探测符号/事件及相应权限 |
| bpftime | 用户态 eBPF 运行时与 hook 框架，可评估高频 UMD 追踪；设备插桩另行评估后端 | CPU 用户态模式不直接提供任意内核对象访问；动态改写和 agent 会影响现场 |
| tracepoint/trace event | 源码中的稳定语义事件，如 job enqueue/dispatch/complete；供采集工具订阅 | 是事件机制，不是独立分析器；新增需要构建部署；面向 tracefs/perf 的事件通常用 TRACE_EVENT 等定义，普通 DECLARE_TRACE 不等同于完整 trace event |

长期建设可采用 UMD 语义日志/USDT + KMD trace event + 统一 ID；临时调查可补函数探针。发现真实接口再决定方案。

## 按证据缺口选择

| 缺什么 | 候选工具 | 使用限制/回退 |
|---|---|---|
| API/UMD 返回值和调用路径 | 已有日志、bpftrace、uftrace | 核对真实共享库、符号、ABI、优化与架构；uftrace 插桩/动态 patch 受构建支持限制 |
| 系统调用边界 | strace | 可看 ioctl/mmap/poll/futex；私有 ioctl 需 UAPI 解码，不覆盖共享队列直接提交 |
| KMD 调度/中断/等待 | ftrace、trace-cmd、bpftrace/BCC、perf | 先列实际事件与字段；仅追相关路径，注意 tracing 的共享状态和数据丢失 |
| 跨层时间线 | Perfetto；已有兼容 DRM trace 时评估 GPUVis | 需要驱动语义、ID 映射、格式转换与时钟校准；可视化不会自动补因果 |
| 内核对象与崩溃 | drgn/crash、vmcore、匹配的调试符号 | live kernel 对象可能并发变化；dump 不保证包含所有显存/硬件状态 |
| CPU 内核内存破坏/竞态 | KASAN/KCSAN | 需要配置和构建，改变时序；不能直接检查 GPU 指令对显存的访问 |
| 原生 NVIDIA 设备代码/活动 | Nsight Systems、CUPTI、Compute Sanitizer | 自研 CUDA 兼容栈需逐项验证，不能因 API 同名就承诺可用；racecheck 不覆盖所有 GPU 数据竞争 |
| 已缩小范围的具体状态 | GDB、addr2line、匹配符号 | 配合 trace 缩小位置；用户态/内核/设备异步边界不能靠一个调用栈自动贯通 |

Serena 可用时按当前接口做符号/引用搜索；核对其行号基准。宏、Kbuild 条件编译、生成代码或索引超时时回退 `rg`/`git grep`、匹配构建的编译数据库和预处理结果。superpowers/debug-agent 只是可选辅助；不安装也能完成本 skill 的取证、假设验证与收尾检查。

## 生成采集命令前

1. 先只读发现：工具版本/帮助、实际加载库及 build ID、可用探针/trace events 和 `format` 字段。路径来自目标环境；容器路径不一定对应宿主内核看到的对象。
2. 按确认的 ABI 取参数，按真实 UAPI 解码 ioctl；不要照抄 `arg0` 就当作 job 指针。递归、并发和函数缺失返回可破坏简单 entry/return 配对。
3. 过滤相关 PID/上下文/队列；IRQ 和 worker 不应只按原进程 PID 过滤。记录事件量、丢失统计、最长采集时间和输出位置。
4. 说明 attach/detach、停止条件和恢复办法。优先隔离 trace instance；不要清空其他任务的全局 trace 或关闭别人开启的采集。
5. 针对一个明确问题给少量命令；占位符和示意符号明确标注，未替换为验证值前不称为可直接运行。

函数不存在时找真实调用/日志/已有事件；权限/BTF/符号不满足时改用可用日志或补采计划，不把“无法探测”推断成“函数没有执行”。

## bpftime GPU 后端的准入检查

参考对话讨论的是 `eunomia-bpf/bpftime` 的 `example/gpu`，实际采用前固定 commit 并核对实现。分别验证 CPU hook 与设备插桩，CPU 成功不表示 GPU 后端已适配。

- 核对 CPU 架构、目标符号、hook/加载机制，以及实际 fatbin 注册、PTX 提取、模块加载和 kernel 启动路径；检查兼容实现是否完整覆盖。
- 核对后端生成的设备代码、helper、原子/屏障、CPU/GPU 共享内存可见性与时钟语义。API 兼容不保证这些机制兼容。
- 示例的 `SEC("kprobe/<GPU函数>")` 可能是 GPU kernel 插桩命名，不代表 Linux KMD kprobe。KMD 仍需自己的采集路径。
- 多个在途 launch 用独立关联身份；不照搬单槽“最近一次发射”时间。设备计时须独立校准。
- 核对 helper 是否依赖 host 服务、共享内存或自旋等待。这些路径可能与被调查的 hang 同源，不能靠目标恢复后才导出数据。
- 最小试验依次比较无 agent、仅 CPU/API hook、少量 GPU 入口/出口记录；检查结果、事件覆盖、开销和故障复现率。优先有界计数器/记录缓冲，避免无界设备 printf 或同步 host helper。

只有这些检查通过，才把它用于已缩小范围的 GPU 问题。它不替代 submission/job 关联、hang 快照和 Oops 崩溃留证。

## 官方资料入口

需要具体参数或版本能力时再读取：

- [bpftrace](https://github.com/bpftrace/bpftrace)、[BCC](https://github.com/iovisor/bcc)、[bpftime](https://github.com/eunomia-bpf/bpftime)
- [ftrace](https://docs.kernel.org/trace/ftrace.html)、[tracepoints](https://docs.kernel.org/trace/tracepoints.html)
- [Perfetto](https://perfetto.dev/docs/)、[drgn](https://github.com/osandov/drgn)、[uftrace](https://github.com/namhyung/uftrace)
- [Compute Sanitizer](https://docs.nvidia.com/compute-sanitizer/ComputeSanitizer/)
