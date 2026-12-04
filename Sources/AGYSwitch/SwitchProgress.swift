import SwiftUI

struct SwitchProgress: View {
    let phase: SwitchPhase
    let descriptor: ProviderDescriptor
    let accent: ProviderAccent
    let onDismiss: () -> Void

    @Environment(\.theme) private var theme

    var body: some View {
        Group {
            switch phase {
            case .running(_, let current):
                steps(current: current)
            case .succeeded, .failed:
                result
            case .idle:
                EmptyView()
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, Layout.rowInset)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func steps(current: SwitchStage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(SwitchStage.allCases, id: \.self) { stage in
                HStack(spacing: Layout.columnGap) {
                    marker(for: stage, current: current)
                        .frame(width: Layout.leadColumn, height: 14)
                    Text(stage.title(descriptor))
                        .font(.system(size: 12, weight: stage == current ? .medium : .regular))
                        .foregroundStyle(stage.rawValue > current.rawValue ? theme.faint : theme.text)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(phase.statusText(descriptor))
    }

    @ViewBuilder
    private func marker(for stage: SwitchStage, current: SwitchStage) -> some View {
        if stage.rawValue < current.rawValue {
            Image(systemName: "checkmark")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(accent.accent)
        } else if stage == current {
            ProgressView()
                .controlSize(.mini)
        } else {
            Circle()
                .strokeBorder(theme.line, lineWidth: 1.5)
                .frame(width: 8, height: 8)
        }
    }

    private var result: some View {
        HStack(alignment: .top, spacing: Layout.columnGap) {
            Image(systemName: phase.isFailure ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(phase.isFailure ? theme.danger : accent.accent)
                .frame(width: Layout.leadColumn)
                .accessibilityHidden(true)
            Text(phase.statusText(descriptor))
                .font(.system(size: 12))
                .foregroundStyle(phase.isFailure ? theme.danger : theme.text)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(theme.faint)
                    .frame(width: 28, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss")
        }
    }
}
