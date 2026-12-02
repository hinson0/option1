import AppKit
import Smart1Core

struct PasteboardSnapshot: Sendable {
    struct Entry: Sendable {
        let typeRawValue: String
        let data: Data
    }

    struct Item: Sendable {
        let entries: [Entry]
    }

    let items: [Item]
}

@MainActor
final class SystemClipboardManager: ClipboardManaging {
    func snapshot() async -> any Sendable {
        let pasteboard = NSPasteboard.general
        let capturedItems: [PasteboardSnapshot.Item] = (pasteboard.pasteboardItems ?? []).compactMap { item in
            let entries: [PasteboardSnapshot.Entry] = item.types.compactMap { type in
                guard let data = item.data(forType: type) else { return nil }
                return PasteboardSnapshot.Entry(typeRawValue: type.rawValue, data: data)
            }
            return entries.isEmpty ? nil : PasteboardSnapshot.Item(entries: entries)
        }
        return PasteboardSnapshot(items: capturedItems)
    }

    func writeString(_ value: String) async {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(value, forType: .string)
    }

    func restore(_ snapshot: any Sendable) async {
        guard let saved = snapshot as? PasteboardSnapshot else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard !saved.items.isEmpty else { return }

        let nsItems: [NSPasteboardItem] = saved.items.map { item in
            let pbItem = NSPasteboardItem()
            for entry in item.entries {
                pbItem.setData(entry.data, forType: NSPasteboard.PasteboardType(entry.typeRawValue))
            }
            return pbItem
        }
        pasteboard.writeObjects(nsItems)
    }
}
