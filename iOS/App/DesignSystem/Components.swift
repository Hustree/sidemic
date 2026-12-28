import SwiftUI

/// One of the SideMic icons, sized with the text around it.
struct DeskIcon: View {
    enum Name: String {
        case mic, micMuted = "mic-muted", mac, stop, unpaired, scan
    }

    let name: Name
    @ScaledMetric private var size: CGFloat

    init(_ name: Name, size: CGFloat = Tokens.Size.icon) {
        self.name = name
        _size = ScaledMetric(wrappedValue: size)
    }

    var body: some View {
        Image(name.rawValue)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A hardware key: a flat, solid slab in the accent.
/// The outlined form is the latched position, used while muted, and never takes the accent.
struct KeyButtonStyle: ButtonStyle {
    var isOutlined = false
    var minHeight = Tokens.Size.keyHeight

    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Size.keyRadius)
        configuration.label
            .font(.title2.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(isOutlined ? theme.primaryText : theme.onAccent)
            .padding(Tokens.Space.medium)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(isOutlined ? theme.primaryBackground : theme.accent, in: shape)
            .overlay(shape.strokeBorder(isOutlined ? theme.primaryText : theme.accent, lineWidth: 3))
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// A quieter action: a thin frame around its words.
struct FramedButtonStyle: ButtonStyle {
    @Environment(\.theme) private var theme

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Size.keyRadius)
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(theme.primaryText)
            .padding(.horizontal, Tokens.Space.medium)
            .padding(.vertical, Tokens.Space.compact)
            .frame(minHeight: Tokens.Size.minimumTarget)
            .overlay(shape.strokeBorder(theme.secondaryText))
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// The one large word that names a screen's state.
struct StateWord: View {
    let text: String

    @ScaledMetric(relativeTo: .largeTitle) private var size = Tokens.Size.stateWord

    var body: some View {
        Text(text)
            .font(.system(size: min(size, Tokens.Size.stateWord * 1.4), weight: .heavy))
            .fontWidth(.expanded)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A multi-line heading in the same voice as the state words.
struct Headline: View {
    private let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.largeTitle.weight(.heavy))
            .fontWidth(.expanded)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Actions held in thumb reach over the page background.
struct BottomBar<Actions: View>: View {
    @ViewBuilder let actions: Actions

    @Environment(\.theme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.small) { actions }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Tokens.Space.margin)
            .padding(.vertical, Tokens.Space.small)
            .background(theme.primaryBackground)
    }
}

/// Left-aligned page with its actions held at the bottom.
struct Page<Content: View, Actions: View>: View {
    private let showsBar: Bool
    private let content: Content
    private let actions: Actions

    @Environment(\.theme) private var theme

    /// `showsBar` keeps the native navigation bar, for screens reached by pushing.
    init(showsBar: Bool = false, @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.showsBar = showsBar
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.large) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Tokens.Space.margin)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BottomBar { actions }
        }
        .foregroundStyle(theme.primaryText)
        .background(theme.primaryBackground)
        .toolbar(showsBar ? .visible : .hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct Rule: View {
    @Environment(\.theme) private var theme

    var body: some View {
        Rectangle().fill(theme.separator).frame(height: 1).accessibilityHidden(true)
    }
}

/// Secondary text.
struct Quiet: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View { content.foregroundStyle(theme.secondaryText) }
}

extension View {
    func quiet() -> some View { modifier(Quiet()) }
}
