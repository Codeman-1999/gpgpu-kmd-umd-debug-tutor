# 跨层证据链

用于设计埋点、关联异步提交、对照通过/失败版本。字段是建议的内部采集规范，不是对现有驱动接口的假定；先映射到真实对象和路径。

## 事件与身份

最小闭环：API enter/exit、UMD submit、KMD receive/enqueue/dispatch、complete/fault/timeout、fence signal、同步返回、校验结果。按问题补充编译/模块加载、内存映射、依赖就绪、中断和恢复事件。

| 字段组 | 建议内容及用途 |
|---|---|
| 来源 | schema_version、run_id、case_id、iteration、构建版本、设备标识、采集来源 |
| 时间 | timestamp、单位、clock_id、CPU；需要时记录校准样本与误差 |
| 执行域 | pid/tid、context_id、stream/queue_id；worker/IRQ 保留原 job 身份 |
| 因果身份 | api_call_id、submission_id、job_id、父子/依赖关系 |
| 同步 | fence context + seqno、依赖 fence、signal/wait 状态 |
| 结果 | event、原始 status/错误码、错误转换后的 API 返回值 |
| 质量 | 事件序号、buffer/CPU 来源、采样/过滤范围、丢失计数 |

ID 必须在其命名空间内唯一；加 run/device/context 或对象代次，防止跨运行及释放重建后的复用串配。句柄、指针、fd、GPU VA 可复用，不能当永久身份。

显式保留 `API ↔ submission ↔ job ↔ fence` 映射边。批量提交、一 API 多 job、图执行、多个 API 合并时记录一对多/多对一；同一 job 重新调度或重试时记录 attempt/reset generation。不要把时间相邻的事件硬配为同一次操作。

ioctl 返回成功通常只能说明该接口成功，不等于 GPU 执行完成。若真实提交通道是共享队列/doorbell，跟踪 UMD 写入/发布、设备或固件消费及完成路径，不能用“没有 submit ioctl”断言未提交。

## 内存与结果错误

涉及内存时追加 allocation_id/代次、GPU VA 区间、size、内存类型、权限、所属 context、map/unmap/free 及在途引用。用 fault 时刻的映射反查地址，不能拿当前映射倒推历史归属。

输出错误但 API 全成功时，时间线只能缩小责任范围。对照输入、参考结果、编译产物/编译选项、命令描述符、地址映射及输出回读；找第一个产生差异的阶段。浮点比较须沿用 case 的误差规则，不能默认逐位相等。

## 时间域与异步关联

- 保存原始时钟与单位。CPU monotonic、realtime、内核 trace clock、GPU counter 未校准前不可直接相减。
- 通过现场支持的同步采样/时钟映射记录 offset、漂移及误差。CPU realtime-minus-monotonic 不能独自证明 GPU counter 已对齐。
- 未能校准时只比较同一时间域内的顺序和耗时，跨域使用 ID/依赖关系给出偏序，避免报告虚假的 launch latency。
- PID/TID 不能跨 IRQ/worker 恢复因果；全局 `last_launch_time[0]` 会被其他在途 launch 覆盖，即使单 CPU 线程也不安全。

## 采集质量与对照

先选一个稳定失败 case 和可比较的通过基线，固定输入、种子、版本及运行条件。先采最少节点，再对第一处差异加探针；不要一开始全栈高频打印。

采集记录探针成功 attach、事件字段格式、过滤条件、计数/丢失统计、起止窗口和缓冲是否真正导出。没有出口事件可能是未执行、未覆盖、被过滤、丢失或 hang 后无法回读，先区分这些解释。

统一时间线可导入本地 Perfetto：映射逻辑 track、事件 slice/instant、ID 关系和 flow；异步工作跨线程时保持显式关联。JSON/SDK/trace-cmd 等输入要按实际格式转换验证，不能宣称任意日志可直接打开。SQL 分析应按实际 schema 编写。

最终输出一张精简对照：同一关联对象在通过/失败运行中最后完成的阶段、第一处事件/状态/数据差异、尚缺的映射证据。该差异是调查入口，未必就是根因。
