/// 词库（dataset）标识与进度键映射。
///
/// `AppSettings.dataset` 取值为 [datasetOpen] 或 [datasetPrivate]；
/// 每个词库的学习进度使用独立的 datasetId 隔离存储。
const String datasetOpen = 'open';
const String datasetPrivate = 'private';

/// 是否为本地私有词库。
bool isPrivateDataset(String dataset) => dataset == datasetPrivate;

/// 词库对应的进度 datasetId（进度键按此隔离）。
String progressDatasetId(String dataset) =>
    isPrivateDataset(dataset) ? 'word-atlas-private' : 'word-atlas-open';
