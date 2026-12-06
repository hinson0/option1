using Option1.Core;
using Xunit;

namespace Option1.Core.Tests;

public sealed class TranslationCoordinatorTests
{
    private static AppConfig ConfigWithKey() => AppConfig.Default with
    {
        Api = new ApiConfig("sk-test", ApiConfig.DefaultBaseUrl, ApiConfig.DefaultModel)
    };

    [Fact]
    public async Task EditableTargetTranslatesPastesAndRestoresClipboard()
    {
        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText("你好", FromSelection: false, IsEditableTarget: true)
        };
        var clipboard = new FakeClipboardManager("original-clip");
        var translator = new FakeTranslator(_ => Task.FromResult("Hello"));
        var hud = new FakeHudPresenter();
        var card = new FakeResultCardPresenter();

        var coordinator = new TranslationCoordinator(interactor, clipboard, translator, hud, card);
        await coordinator.TriggerAsync(new TranslationMode.Colloquial(), ConfigWithKey());

        Assert.Equal(["Hello"], clipboard.WrittenStrings);
        Assert.Equal(1, interactor.PasteCount);
        Assert.Equal(1, clipboard.RestoreCalls);
        Assert.Equal("original-clip", clipboard.CurrentValue);
        Assert.Empty(card.ShownPayloads);
        Assert.Equal(["英语 · 口语"], hud.TranslatingLabels);
        Assert.True(hud.HiddenCount >= 1);
        Assert.Empty(hud.Errors);
    }

    [Fact]
    public async Task FocusChangeCancelsPasteAndRestoresOriginalClipboard()
    {
        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText("你好", FromSelection: true, IsEditableTarget: true)
        };
        var clipboard = new FakeClipboardManager("keep-me");
        var translator = new FakeTranslator(_ =>
        {
            interactor.FocusIdentity = (200, 2000);
            return Task.FromResult("Hello");
        });
        var hud = new FakeHudPresenter();

        var coordinator = new TranslationCoordinator(interactor, clipboard, translator, hud);
        await coordinator.TriggerAsync(new TranslationMode.Colloquial(), ConfigWithKey());

        Assert.Equal(0, interactor.PasteCount);
        Assert.Empty(clipboard.WrittenStrings);
        Assert.Equal(1, clipboard.RestoreCalls);
        Assert.Equal("keep-me", clipboard.CurrentValue);
        Assert.Contains("已切换窗口，已取消替换", hud.Errors);
    }

    [Fact]
    public async Task ReadOnlyTargetRestoresClipboardBeforeShowingCard()
    {
        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText("Read-only paragraph", FromSelection: true, IsEditableTarget: false)
        };
        var clipboard = new FakeClipboardManager("user-image-or-text");
        var translator = new FakeTranslator(_ => Task.FromResult("只读段落"));
        var hud = new FakeHudPresenter();
        var card = new FakeResultCardPresenter();

        var config = ConfigWithKey() with
        {
            Persona = PersonaConfig.Default with { InPlaceSelection = new ActivePersonaSelection.Preset(PersonaPreset.Formal) }
        };
        var coordinator = new TranslationCoordinator(interactor, clipboard, translator, hud, card);
        await coordinator.TriggerAsync(config.Persona.ResolvedInPlaceMode, config);

        Assert.Equal(0, interactor.PasteCount);
        Assert.Empty(clipboard.WrittenStrings);
        Assert.Equal(1, clipboard.RestoreCalls);
        Assert.Equal("user-image-or-text", clipboard.CurrentValue);
        var shown = Assert.Single(card.ShownPayloads);
        Assert.Equal("只读段落", shown.TranslatedText);
        Assert.Equal("书面", Assert.IsType<TranslationMode.Persona>(shown.Mode).Label);
        Assert.Equal("Ctrl+1", shown.HotkeyDisplay);
        Assert.Equal(TranslationPresentation.Auto, shown.Presentation);
    }

    [Theory]
    [InlineData(true, true)]
    [InlineData(true, false)]
    [InlineData(false, true)]
    public async Task ResultCardRestoresClipboardAndSkipsPasteForEditableAndReadOnlyTargets(bool isEditableTarget, bool fromSelection)
    {
        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText("你好", FromSelection: fromSelection, IsEditableTarget: isEditableTarget)
        };
        var clipboard = new FakeClipboardManager("original-clip");
        var translator = new FakeTranslator(_ => Task.FromResult("Hello"));
        var hud = new FakeHudPresenter();
        var card = new FakeResultCardPresenter
        {
            OnShow = () =>
            {
                Assert.Equal(1, clipboard.RestoreCalls);
                Assert.Equal("original-clip", clipboard.CurrentValue);
                Assert.Equal(1, hud.HiddenCount);
            }
        };
        var config = ConfigWithKey() with
        {
            Translation = new TranslationBehaviorConfig(TranslationDirection.Auto, ShowCardOnReadOnly: false)
        };

        var coordinator = new TranslationCoordinator(interactor, clipboard, translator, hud, card);
        var mode = config.Persona.ResolvedPopupMode;
        await coordinator.TriggerAsync(mode, config, presentation: TranslationPresentation.ResultCard);

        var shown = Assert.Single(card.ShownPayloads);
        Assert.Equal("Hello", shown.TranslatedText);
        Assert.Equal(mode, shown.Mode);
        Assert.Equal(TranslationPresentation.ResultCard, shown.Presentation);
        Assert.Equal("Ctrl+2", shown.HotkeyDisplay);
        Assert.Empty(clipboard.WrittenStrings);
        Assert.Equal(0, interactor.PasteCount);
        Assert.Empty(hud.Errors);
    }

    [Fact]
    public async Task ResultCardStillShowsAfterForegroundWindowChangesDuringTranslation()
    {
        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText("你好", FromSelection: true, IsEditableTarget: true)
        };
        var clipboard = new FakeClipboardManager("original-clip");
        var translator = new FakeTranslator(_ =>
        {
            interactor.FocusIdentity = (200, 2000);
            return Task.FromResult("Hello");
        });
        var hud = new FakeHudPresenter();
        var card = new FakeResultCardPresenter();
        var config = ConfigWithKey() with
        {
            Hotkeys = HotkeyConfig.Default with { Popup = new HotkeyBinding(0x50, HotkeyModifiers.Alt) }
        };

        var coordinator = new TranslationCoordinator(interactor, clipboard, translator, hud, card);
        await coordinator.TriggerAsync(new TranslationMode.Colloquial(), config, presentation: TranslationPresentation.ResultCard);

        Assert.Equal("Alt+P", Assert.Single(card.ShownPayloads).HotkeyDisplay);
        Assert.Empty(hud.Errors);
        Assert.Empty(clipboard.WrittenStrings);
        Assert.Equal(0, interactor.PasteCount);
    }

    [Fact]
    public async Task ResultCardWithoutPresenterRestoresClipboardAndHidesHudWithoutPasting()
    {
        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText("你好", FromSelection: false, IsEditableTarget: true)
        };
        var clipboard = new FakeClipboardManager("original-clip");
        var translator = new FakeTranslator(_ => Task.FromResult("Hello"));
        var hud = new FakeHudPresenter();

        var coordinator = new TranslationCoordinator(interactor, clipboard, translator, hud);
        await coordinator.TriggerAsync(new TranslationMode.Colloquial(), ConfigWithKey(), presentation: TranslationPresentation.ResultCard);

        Assert.Equal(1, clipboard.RestoreCalls);
        Assert.Equal("original-clip", clipboard.CurrentValue);
        Assert.Empty(clipboard.WrittenStrings);
        Assert.Equal(0, interactor.PasteCount);
        Assert.Equal(["英语 · 口语"], hud.TranslatingLabels);
        Assert.Equal(1, hud.HiddenCount);
        Assert.Empty(hud.Errors);
    }

    [Fact]
    public async Task RapidRetriggerCancelsFirstRunAndPreservesOriginalClipboard()
    {
        var tcs1 = new TaskCompletionSource<string>();
        var callIndex = 0;

        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText("测试", FromSelection: false, IsEditableTarget: true)
        };
        var clipboard = new FakeClipboardManager("pre-trigger-clip");
        var translator = new FakeTranslator(async ct =>
        {
            var idx = Interlocked.Increment(ref callIndex);
            if (idx == 1)
            {
                using var reg = ct.Register(() => tcs1.TrySetCanceled(ct));
                return await tcs1.Task;
            }
            return "Second result";
        });
        var hud = new FakeHudPresenter();

        var coordinator = new TranslationCoordinator(interactor, clipboard, translator, hud);
        var run1 = coordinator.TriggerAsync(new TranslationMode.Colloquial(), ConfigWithKey());
        await Task.Delay(30);
        var run2 = coordinator.TriggerAsync(new TranslationMode.Persona("书面", "Formal"), ConfigWithKey());

        await Task.WhenAll(run1, run2);

        Assert.Equal(1, clipboard.SnapshotCalls);
        Assert.Equal(["Second result"], clipboard.WrittenStrings);
        Assert.Equal(1, interactor.PasteCount);
        Assert.Equal(1, clipboard.RestoreCalls);
        Assert.Equal("pre-trigger-clip", clipboard.CurrentValue);
    }

    [Fact]
    public async Task OverMaxLengthAndTranslatorErrorsRestoreClipboard()
    {
        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText(new string('a', TranslationCoordinator.MaxInputCharacters + 1), true, true)
        };
        var clipboard = new FakeClipboardManager("orig");
        var translator = new FakeTranslator(_ => Task.FromResult("never"));
        var hud = new FakeHudPresenter();

        var coordinator = new TranslationCoordinator(interactor, clipboard, translator, hud);
        await coordinator.TriggerAsync(new TranslationMode.Colloquial(), ConfigWithKey());
        Assert.Contains("选中文本过长", Assert.Single(hud.Errors));
        Assert.Equal(1, clipboard.RestoreCalls);

        interactor.Captured = new CapturedText("hello", true, true);
        var failingTranslator = new FakeTranslator(_ => throw new Option1Exception(Option1ErrorKind.ApiError, "bad", 500));
        var coordinator2 = new TranslationCoordinator(interactor, clipboard, failingTranslator, hud);
        await coordinator2.TriggerAsync(new TranslationMode.Colloquial(), ConfigWithKey());
        Assert.Contains("翻译接口错误 (500)", hud.Errors);
        Assert.Equal(2, clipboard.RestoreCalls);
    }

    [Fact]
    public async Task ClipboardWriteFailureAndElevatedPasteErrorRestoreClipboardAndShowError()
    {
        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText("hello", true, true)
        };
        var busyClipboard = new FakeClipboardManager("keep-original") { ThrowOnWrite = true };
        var translator = new FakeTranslator(_ => Task.FromResult("你好"));
        var hud = new FakeHudPresenter();

        var coord1 = new TranslationCoordinator(interactor, busyClipboard, translator, hud);
        await coord1.TriggerAsync(new TranslationMode.Colloquial(), ConfigWithKey());
        Assert.Equal(1, busyClipboard.RestoreCalls);
        Assert.Equal("keep-original", busyClipboard.CurrentValue);
        Assert.Contains("剪贴板正被其他程序占用，请稍后重试", hud.Errors);

        var okClipboard = new FakeClipboardManager("keep-original-2");
        interactor.ThrowOnPaste = true;
        var coord2 = new TranslationCoordinator(interactor, okClipboard, translator, hud);
        await coord2.TriggerAsync(new TranslationMode.Colloquial(), ConfigWithKey());
        Assert.Equal(1, okClipboard.RestoreCalls);
        Assert.Equal("keep-original-2", okClipboard.CurrentValue);
        Assert.Contains("目标窗口为管理员权限，无法自动替换", hud.Errors);
    }

    [Fact]
    public async Task CantoneseTargetPropagatesToHudTranslatorAndCardPayload()
    {
        var interactor = new FakeTextInteractor
        {
            FocusIdentity = (100, 1000),
            Captured = new CapturedText("这个需求改完我马上发你", FromSelection: true, IsEditableTarget: true)
        };
        var clipboard = new FakeClipboardManager("orig");
        var translator = new FakeTranslator(_ => Task.FromResult("呢个需求改完我即刻发畀你。"));
        var hud = new FakeHudPresenter();
        var card = new FakeResultCardPresenter();

        var config = ConfigWithKey() with
        {
            Translation = TranslationBehaviorConfig.Default with
            {
                TargetLanguage = new TargetLanguageChoice.Preset(TranslationLanguage.Cantonese)
            }
        };

        var coordinator = new TranslationCoordinator(interactor, clipboard, translator, hud, card);
        await coordinator.TriggerAsync(config.Persona.ResolvedPopupMode, config, presentation: TranslationPresentation.ResultCard);

        Assert.Equal(["粤语 · 书面"], hud.TranslatingLabels);
        Assert.Equal(TranslationLanguage.Cantonese, translator.LastTargetLanguage?.Preset);
        var payload = Assert.Single(card.ShownPayloads);
        Assert.Equal(new TargetLanguageChoice.Preset(TranslationLanguage.Cantonese), payload.TargetLanguageChoice);
        Assert.Equal("粤语", payload.ResolvedTargetLanguage?.DisplayName);
    }

    private sealed class FakeTextInteractor : ITextInteractor
    {
        public (nint WindowHandle, int ProcessId)? FocusIdentity { get; set; }
        public CapturedText? Captured { get; set; }
        public int PasteCount { get; private set; }
        public bool ThrowOnPaste { get; set; }

        public Task<(nint WindowHandle, int ProcessId)?> ForegroundWindowIdentityAsync(CancellationToken cancellationToken = default) =>
            Task.FromResult(FocusIdentity);

        public Task<CapturedText?> CaptureSelectionOrWholeBoxAsync(CancellationToken cancellationToken = default) =>
            Task.FromResult(Captured);

        public Task PasteAndSettleAsync(CancellationToken cancellationToken = default)
        {
            if (ThrowOnPaste)
            {
                throw new Option1Exception(Option1ErrorKind.ElevatedTargetBlocked);
            }
            PasteCount++;
            return Task.CompletedTask;
        }
    }

    private sealed class FakeClipboardManager : IClipboardManager
    {
        public object? CurrentValue { get; private set; }
        public int SnapshotCalls { get; private set; }
        public int RestoreCalls { get; private set; }
        public bool ThrowOnWrite { get; set; }
        public List<string> WrittenStrings { get; } = [];

        public FakeClipboardManager(object? initial)
        {
            CurrentValue = initial;
        }

        public Task<object?> SnapshotAsync(CancellationToken cancellationToken = default)
        {
            SnapshotCalls++;
            return Task.FromResult(CurrentValue);
        }

        public Task WriteStringAsync(string value, CancellationToken cancellationToken = default)
        {
            if (ThrowOnWrite)
            {
                throw new Option1Exception(Option1ErrorKind.ClipboardBusy);
            }
            WrittenStrings.Add(value);
            CurrentValue = value;
            return Task.CompletedTask;
        }

        public Task RestoreAsync(object? snapshot, CancellationToken cancellationToken = default)
        {
            RestoreCalls++;
            CurrentValue = snapshot;
            return Task.CompletedTask;
        }
    }

    private sealed class FakeTranslator : ITranslator
    {
        private readonly Func<CancellationToken, Task<string>> _handler;
        public TranslationLanguage? LastNativeLanguage { get; private set; }
        public ResolvedTargetLanguage? LastTargetLanguage { get; private set; }

        public FakeTranslator(Func<CancellationToken, Task<string>> handler)
        {
            _handler = handler;
        }

        public Task<string> TranslateAsync(
            string text,
            TranslationMode mode,
            TranslationDirection direction,
            TranslationLanguage nativeLanguage,
            ResolvedTargetLanguage targetLanguage,
            ApiConfig config,
            CancellationToken cancellationToken = default)
        {
            LastNativeLanguage = nativeLanguage;
            LastTargetLanguage = targetLanguage;
            return _handler(cancellationToken);
        }
    }

    private sealed class FakeHudPresenter : IHudPresenter
    {
        public List<string> TranslatingLabels { get; } = [];
        public List<string> Errors { get; } = [];
        public int HiddenCount { get; private set; }

        public Task ShowTranslatingAsync(string label, CancellationToken cancellationToken = default)
        {
            TranslatingLabels.Add(label);
            return Task.CompletedTask;
        }

        public Task ShowErrorAsync(string message, CancellationToken cancellationToken = default)
        {
            Errors.Add(message);
            return Task.CompletedTask;
        }

        public Task HideAsync(CancellationToken cancellationToken = default)
        {
            HiddenCount++;
            return Task.CompletedTask;
        }
    }

    private sealed class FakeResultCardPresenter : IResultCardPresenter
    {
        public List<TranslationCardPayload> ShownPayloads { get; } = [];
        public Action? OnShow { get; init; }

        public Task ShowResultAsync(TranslationCardPayload payload, CancellationToken cancellationToken = default)
        {
            OnShow?.Invoke();
            ShownPayloads.Add(payload);
            return Task.CompletedTask;
        }

        public Task HideAsync(CancellationToken cancellationToken = default) => Task.CompletedTask;
    }
}
