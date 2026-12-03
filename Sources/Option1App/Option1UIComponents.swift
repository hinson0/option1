import SwiftUI

struct Option1Card<Content: View>: View {
    let header: String?
    let trailingText: String?
    @ViewBuilder let content: Content

    init(
        header: String? = nil,
        trailingText: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.header = header
        self.trailingText = trailingText
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let header {
                HStack {
                    Text(header)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Option1Theme.textPrimary)
                    Spacer()
                    if let trailingText {
                        Text(trailingText)
                            .font(.system(size: 12))
                            .foregroundStyle(Option1Theme.textSecondary)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 13)
                .padding(.bottom, 10)

                Rectangle()
                    .fill(Option1Theme.divider)
                    .frame(height: 1)
            }

            content
        }
        .background(Option1Theme.cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: Option1Theme.cardRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Option1Theme.cardRadius, style: .continuous)
                .stroke(Option1Theme.border, lineWidth: 1)
        )
    }
}

struct Option1SettingRow<Trailing: View>: View {
    let title: String
    let subtitle: String?
    @ViewBuilder let trailing: Trailing

    init(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(Option1Theme.textPrimary)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(Option1Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 8)

            trailing
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}

struct Option1RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(Option1Theme.divider)
            .frame(height: 1)
    }
}

struct Option1SegmentedBar<Item: Identifiable & Equatable>: View {
    let items: [Item]
    let selection: Item
    let title: (Item) -> String
    let onSelect: (Item) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                let isSelected = (item == selection)
                Button {
                    onSelect(item)
                } label: {
                    Text(title(item))
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? Option1Theme.textPrimary : Option1Theme.textSecondary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(isSelected ? Option1Theme.cardBackground : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Option1Theme.controlBackground)
        )
    }
}
