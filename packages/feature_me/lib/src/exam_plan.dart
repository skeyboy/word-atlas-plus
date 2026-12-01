/// 考试计划反推公式已下沉到 core（`package:word_atlas_core/core.dart`），
/// 供 `StudySessionService.todayPlan` 与 Me 页面共用同一份实现。
///
/// 这里保留 re-export，避免 Me 包内与其他 feature 的既有 import 失效。
export 'package:word_atlas_core/core.dart'
    show ExamPlan, ExamPlanStatus, computeExamPlan, examTargetLevel, parseExamDate;
