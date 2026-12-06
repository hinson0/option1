# 实施计划：多语言与粤语双向互译及界面优化

对应规格：[SPEC-multilingual-translation.md](../specs/SPEC-multilingual-translation.md)

## 阶段划分

1. **macOS 核心层（`Option1Core`）**
   - 新增 `TranslationLanguage`、`TargetLanguageChoice`、`ResolvedTargetLanguage` 及 `TranslationDirection`（兼容 `"toEnglish"` 与 `"toTarget"`）。
   - 扩展 `TranslationBehaviorConfig`（`nativeLanguage`、`targetLanguage`、`customTargetLanguage`）与 `UIConfig`（`showMenuBarLanguageBadge`），保持旧配置 JSON 兼容。
   - 去英语化 `PersonaPreset.instruction` 默认文案。
   - 升级 `PromptBuilder`（多语言双向/单向规则 + 粤语特别判别 + 保留 Rule 4 去噪规则）。
   - 升级 `TranslationClient`、`Translator`、`TranslationCoordinator`、`TranslationCardPayload`（传递语种参数、HUD 展示 `语种 · 风格`）。

2. **macOS 界面层（`Option1App`）**
   - `Option1ViewModel`：侧边栏新增独立 `.languages` Tab（`globe`），`.model` 图标改为 `brain`；新增语言读写/避重/自定义校验/短标开关方法。
   - `LanguagesTabView`（新建）：独立「翻译语言」页，平铺全部内置语种 + 自定义键帽网格、自定义输入框以及「母语与互译方向」卡。
   - `QuickTranslateTabView`：顶部场景预览卡全宽底栏平铺 + 语种联动；精简「翻译策略」卡。
   - `MainWindowView`：侧边栏接入 `.languages` Tab；底部状态锚点展示 `目标语言 · 模型名`。
   - `Option1AppMain`：菜单栏动态短标渲染（受 `showMenuBarLanguageBadge` 开关控制）；快捷菜单新增 1 步目标语言切换与「更多语言…」子菜单；透传浮窗临时语言重译。
   - `TranslationResultPanel`：精简标题，Header 并排目标语言与风格下拉菜单，仅本次临时重译。
   - `GeneralTabView`：增加「菜单栏显示当前语种短标」开关。
   - `ModelTabView`：清理 `.smart1` 冗余副标题字眼。

3. **Windows 核心层与界面层（`Option1.Core` & `Option1.App`）**
   - 对齐更新 `Config.cs`、`Option1Types.cs`、`PromptBuilder.cs`、`TranslationClient.cs`、`TranslationCoordinator.cs`。
   - 对齐更新 `MainViewModel.cs`、`App.xaml.cs`、`QuickTranslatePage.xaml/.cs`、`MainWindow.xaml/.cs`、`TrayIconManager.cs`、`TranslationResultWindow.xaml/.cs`、`StatusHUDWindow`。

4. **双端测试与验证**
   - 更新并补充 Swift Testing（`swift test`）与 `swift build`。
   - 检查本机是否安装 `dotnet` 并运行 `dotnet test` / `dotnet build`（若无 `dotnet`，执行完整静态检查并如实说明）。
