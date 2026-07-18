
参考 @STRUCTURE.md 了解项目背景。
当前任务：新增 logs 类型的use case
输入的日志信息中包含交易的实时的日志记录信息，大概有几类：交易启动，交易失败，交易完成，交易执行中
每一类日志记录包含呢了 交易类型，交易ID，当前时间戳，关联系统名称
首先我们在 sample-data/sample-txn.log 中根据以上特征生成样本日志(英文)，然后创建 Instana OpenTelemetry integration Use Case， 要求：
- OpenTelemetry Collector 接收上述类型的交易日志并转换成metric数据，然后到 export 到 Instana 以及本地文件 
- OpenTelemetry Collector 解析上述交易日志后，需要生成对应的 Attributes，例如： 交易类型，交易ID，当前时间戳，关联系统名称
- OpenTelemetry Collector 同时还需要完成计算，这个计算主要是计算出交易执行的时长，而这个时长是两条交易记录的时间戳数据相减的结果。例如先后接收到两条匹配的交易日志，其 交易类型，交易ID，关联系统名称 都相同，然后前一条是 交易启动 日志，后一条是 交易完成 日志，那么交易执行时长即为该两条日志的时间戳的差值

先讨论实现方式与可行性，可以提出你需要进一步了解的问题。







日志来源：我们可以先假定是从文件读取（filelog）
时长计算的期望形态：要求 Collector 侧强制计算，因为实际情况是应用侧不可能修改，Instana端也没有可用的计算功能
本地文件 exporter：输出 JSON 格式
sample-txn.log 的路径：放在 use case 目录下的 examples/ 里

关于时长计算，otel collector 的 processor 可以通过内存db，或者local file来持久化交易实例信息，再进行计算么？