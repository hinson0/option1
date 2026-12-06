# option1

> **English** | [Simplified Chinese](./README.zh-CN.md)

`option1` translates between Chinese and English with two global shortcuts on macOS and Windows.

[Download option1](https://github.com/hinson0/option1/releases/latest)

## Features

| Action | macOS default | Windows default | Default Translation Style |
| --- | --- | --- | --- |
| Translate in place | `⌥1` | `Ctrl+1` | Conversational |
| Popup preview | `⌥2` | `Ctrl+2` | Formal |

- **Translate in place** replaces the selected text in an editable field, or the whole field if nothing is selected. Undo with `⌘Z` on macOS or `Ctrl+Z` on Windows. For read-only selections on web pages or in PDFs, enable the read-only card in Quick Translation settings to see the translation.
- **Popup preview** translates the selection, including read-only text, or the whole input field if nothing is selected. It always shows the translation in a comparison card (浮窗对照译文) and leaves the original intact, even when the read-only card setting is off. Switch styles in the card to retranslate, click Copy to copy the translation, or dismiss it with `Esc` or a click outside.
- **Customize each shortcut** in Quick Translation settings. Changing a binding or restoring its default checks for conflicts with the other shortcut. Each shortcut has its own Translation Style. Choose a Style Preset from Conversational, Formal, Computing, Medical, Academic, or Custom.
- **Automatic text cleanup** uses context to correct obvious typos and speech-to-text errors. It drops meaningless fillers while preserving the speaker’s emotion and tone.

**Upgrading a three-shortcut configuration** is automatic. Translate in place keeps your first binding and uses Conversational. Popup preview takes your second binding and keeps your previously selected style. The old third binding (default `⌥3` / `Ctrl+3`) is removed. Your API key and all prompts are preserved.

## Demo

### Translate selected text in place

https://github.com/user-attachments/assets/2dc89158-8137-4839-a73f-5f7606e90b58

### Conversational in-place translation in WeChat (`⌥1`)

https://github.com/user-attachments/assets/c1d29cc4-a13f-4ccb-970d-3be959540e43

See the [macOS screenshots](./README.zh-CN.md#%E7%95%8C%E9%9D%A2%E6%88%AA%E5%9B%BE).
