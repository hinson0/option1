# 项目约定（`option1`）

## 文档目录规范
所有非代码过程文档统一收口在 `docs/` 下的按需子目录（**不要**提前建空目录，也**不要**把 `SPEC.md` 或 `tasks/` 放在仓库根目录）：

- `docs/specs/`：主规格 `SPEC.md` 及后续增量规格 `SPEC-<slug>.md`
- `docs/plans/`：实施计划 `plan.md` 与任务清单 `todo.md`
- `docs/intent/`：按需留档的意图记录

## 发版与打 Tag 约定
- 推送 `v*` 标签后，**必须持续跟踪对应 GitHub Actions 发布流水线**（如 `gh run watch`）直到所有 Job 通过且 GitHub Release 产物上线，才能向用户汇报完成并请用户验收。
- 若发布流水线失败，立即拉取失败日志定位根因、在本地修复验证、重新打标推送并盯到全绿为止；不要在刚 `git push` 完就提前宣告发版成功。
- macOS CI（`macos-15`）使用 Xcode 16.4 / Swift 6.1.2，向 SwiftUI `Binding(get:set:)` 传入 `@MainActor` 方法时必须显式包一层闭包（如 `set: { viewModel.foo($0) }`），避免直接传方法引用触发 Swift 6.1.2 IRGen 崩溃。
