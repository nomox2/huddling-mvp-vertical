import SwiftUI

/// Mac 기본 체크박스는 시스템 강조색(파랑)을 따르므로, 앱의 민트색으로 직접 그린다.
struct MintCheckbox: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                    .fill(configuration.isOn ? AnyShapeStyle(Color(nsColor: MenuBarIcon.mint)) : AnyShapeStyle(.primary.opacity(0.08)))
                    .strokeBorder(.primary.opacity(configuration.isOn ? 0 : 0.2))
                    .overlay {
                        if configuration.isOn {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                        }
                    }
                    .frame(width: 16, height: 16)
                configuration.label
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.checkbox)
        }
    }
}

/// "일정 등록하기"처럼 가장 중요한 버튼. 민트색 위에서 잘 읽히도록 글자는 어두운 색을 쓴다.
struct MintButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(isEnabled ? AnyShapeStyle(.black.opacity(0.85)) : AnyShapeStyle(.tertiary))
            .padding(.vertical, 5)
            .padding(.horizontal, 10)
            .background(isEnabled ? AnyShapeStyle(Color(nsColor: MenuBarIcon.mint)) : AnyShapeStyle(.primary.opacity(0.06)),
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Rectangle())
    }
}
